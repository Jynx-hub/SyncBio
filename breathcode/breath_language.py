"""BreathCode V1: fixed two-symbol reply selection, independent of sensing and AI.

All times use a monotonic clock supplied by the caller. No device I/O, API calls,
text-to-speech or patient data storage. Python 3.10+.
"""
from dataclasses import dataclass
from enum import Enum
import math
import time
import uuid

CODES = ('..', '.-', '-.', '--')

class Phase(str, Enum):
    INACTIVE = 'inactive'
    READY = 'ready'
    RECEIVING = 'receiving'
    CONFIRM = 'confirm'
    COMPLETED = 'completed'
    CANCELLED = 'cancelled'
    EXPIRED = 'expired'

@dataclass(frozen=True)
class Response:
    code: str
    text: str

@dataclass(frozen=True)
class Result:
    event: str
    phase: Phase
    menu_id: str | None
    pattern: str = ''
    candidate: str | None = None
    selected: str | None = None


def encode_responses(responses):
    """Take up to four distinct nonblank strings, preserving their order."""
    if isinstance(responses, (str, bytes)):
        raise ValueError('responses must be a sequence of strings')
    unique, seen = [], set()
    for text in responses:
        if not isinstance(text, str):
            raise ValueError('each response must be a string')
        text = ' '.join(text.split())
        key = text.casefold().rstrip('.!?').strip()
        if key and key not in seen:
            unique.append(text)
            seen.add(key)
        if len(unique) == 4:
            break
    if not unique:
        raise ValueError('at least one response is required')
    return tuple(Response(code, text) for code, text in zip(CODES, unique))


class ResponseSelector:
    """A session-scoped state machine; only confirmed selections emit text.

    Two symbols select, a further dot confirms, a dash rejects and retries.
    Uncertain or poor-quality input clears a partial/candidate selection.
    The host must open/arm menus deliberately and feed only intentional events.
    This is not a physiological classifier or a clinically validated AAC device.
    """
    def __init__(self, *, menu_timeout=90.0, symbol_timeout=20.0,
                 confirmation_timeout=20.0, clock=time.monotonic):
        values = (menu_timeout, symbol_timeout, confirmation_timeout)
        if any(not math.isfinite(v) or v <= 0 for v in values):
            raise ValueError('timeouts must be finite and positive')
        self.menu_timeout, self.symbol_timeout, self.confirmation_timeout = values
        self.clock = clock
        self.phase = Phase.INACTIVE
        self.menu_id = None
        self.responses = ()
        self.pattern = ''
        self.candidate = None
        self.started = self.last_input = self.last_time = None
        self.seen_events = set()

    def _time(self, now):
        now = float(self.clock() if now is None else now)
        if not math.isfinite(now) or (self.last_time is not None and now < self.last_time):
            raise ValueError('time must be finite and monotonic')
        self.last_time = now
        return now

    @property
    def active(self):
        return self.phase in (Phase.READY, Phase.RECEIVING, Phase.CONFIRM)

    def _result(self, event, selected=None):
        return Result(event, self.phase, self.menu_id, self.pattern,
                      self.candidate, selected)

    def _reset(self):
        self.phase = Phase.READY
        self.pattern = ''
        self.candidate = None
        self.last_input = None

    def open_menu(self, responses, *, now=None):
        now = self._time(now)
        self._expire(now)
        if self.active:
            raise RuntimeError('menu already active; cancel or finish before replacing it')
        choices = encode_responses(responses)
        self.menu_id = uuid.uuid4().hex
        self.responses = choices
        self.started = now
        self.seen_events.clear()
        self._reset()
        return self._result('menu_opened')

    def _expire(self, now):
        if not self.active:
            return None
        if now - self.started >= self.menu_timeout:
            self._reset()
            self.phase = Phase.EXPIRED
            return 'menu_expired'
        if self.last_input is not None:
            timeout = self.confirmation_timeout if self.phase == Phase.CONFIRM else self.symbol_timeout
            if now - self.last_input >= timeout:
                self._reset()
                return 'selection_expired'
        return None

    def tick(self, *, now=None):
        event = self._expire(self._time(now))
        return self._result(event or 'state')

    def cancel(self, *, menu_id, now=None):
        if menu_id != self.menu_id or self.menu_id is None:
            return self._result('stale_menu')
        self._expire(self._time(now))
        if self.active:
            self._reset()
            self.phase = Phase.CANCELLED
            return self._result('cancelled')
        return self._result('inactive')

    def feed(self, symbol, *, menu_id, event_id, uncertain=False,
             signal_ok=True, now=None):
        if menu_id != self.menu_id or self.menu_id is None:
            return self._result('stale_menu')
        if symbol not in ('.', '-'):
            raise ValueError('symbol must be dot (.) or dash (-)')
        if not isinstance(event_id, str) or not event_id:
            raise ValueError('event_id must be a nonempty string')
        if type(uncertain) is not bool or type(signal_ok) is not bool:
            raise ValueError('uncertain and signal_ok must be booleans')
        now = self._time(now)
        expired = self._expire(now)
        if event_id in self.seen_events:
            return self._result('duplicate_event')
        if not self.active:
            return self._result(expired or 'inactive')
        self.seen_events.add(event_id)
        if expired:
            # Never reinterpret the late symbol as the start of a new command.
            return self._result(expired)
        if uncertain or not signal_ok:
            self._reset()
            return self._result('uncertain_input' if uncertain else 'poor_signal')
        if self.phase == Phase.CONFIRM:
            if symbol == '-':
                self._reset()
                return self._result('rejected')
            text = self.candidate
            self.phase = Phase.COMPLETED
            return self._result('confirmed', selected=text)
        self.pattern += symbol
        self.last_input = now
        if len(self.pattern) == 1:
            self.phase = Phase.RECEIVING
            return self._result('symbol_received')
        response = next((r for r in self.responses if r.code == self.pattern), None)
        if response is None:
            self._reset()
            return self._result('unassigned_code')
        self.candidate = response.text
        self.phase = Phase.CONFIRM
        return self._result('candidate_ready')
