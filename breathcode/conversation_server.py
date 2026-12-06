"""The Conversation tab's routes on the reply server: `POST /hear`, `GET /conversation`, `POST /pick`.

The phone uploads what the caregiver said (audio, or typed text). The server transcribes it, opens offline rule cards
at once as the active menu, and swaps in AI cards later if `--live-ai` answers while the menu is untouched. The
patient picks by breathing a card's code through the existing `breathtalk live` → `/symbol` path, or by tapping.
Every pick is logged locally. Nothing here prints conversation text.
"""
import json
import threading
import uuid
from breath_language import Phase, encode_responses
from conversation import (ConversationLog, context_lines, key, merge_cards, now_iso, rank_with_history,
                          similar_exchanges)
from offline_replies import offline_replies
from transcriber import audio_kind, check_audio

NOTICE = 'Audio is sent to OpenAI on the Mac for transcription.'
MAX_AUDIO = 2 * 1024 * 1024
MAX_JSON = 16384
# When the audio couldn't be turned into words: cards that still let the patient answer.
UNHEARD = ['Please repeat.', 'I need water.', 'I need assistance.', 'I want to explain.']


class HTTPError(Exception):
    def __init__(self, status, message, extra=None):
        super().__init__(message)
        self.status, self.message, self.extra = status, message, extra or {}


def run_in_thread(work):
    threading.Thread(target=work, name='conversation-ai', daemon=True).start()


class ConversationRoutes:
    """Holds the current exchange. Every selector change happens under the server's lock; transcription and the AI
    call run outside it, so the relay's polls never wait on OpenAI."""

    def __init__(self, *, log=None, transcriber=None, ryan=None, ai_runner=run_in_thread):
        self.log = log if log is not None else ConversationLog()
        self.transcriber = transcriber
        self.ryan = ryan
        self.ai_runner = ai_runner
        self.current = None

    # MARK: HTTP

    def handle_get(self, handler, selector, lock):
        with lock:
            selector.tick()
            handler.send_json(self.view(selector) if self.current else {'exchange_id': None})

    def handle_post(self, handler, selector, lock):
        try:
            if handler.headers.get('Origin'):
                raise HTTPError(403, 'browser cross-origin requests not supported')
            if handler.path == '/hear':
                output = self.hear(handler, selector, lock)
            else:
                output = self.pick(handler, selector, lock)
            handler.send_json(output)
        except HTTPError as exc:
            if exc.status == 413:
                handler.close_connection = True  # the body was never read
            handler.send_json({'error': exc.message, **exc.extra}, exc.status)

    @staticmethod
    def _length(handler, limit):
        raw = handler.headers.get('Content-Length')
        if raw is None:
            raise HTTPError(411, 'Content-Length required')
        try:
            size = int(raw)
        except ValueError:
            raise HTTPError(400, 'invalid Content-Length') from None
        if size <= 0:
            raise HTTPError(411, 'empty request')
        if size > limit:
            raise HTTPError(413, f'request too large (limit {limit} bytes)')
        return size

    @classmethod
    def _json(cls, handler):
        if handler.headers.get_content_type() != 'application/json':
            raise HTTPError(415, 'application/json required')
        size = cls._length(handler, MAX_JSON)
        try:
            body = json.loads(handler.rfile.read(size))
        except ValueError:
            raise HTTPError(400, 'invalid JSON') from None
        if not isinstance(body, dict):
            raise HTTPError(400, 'JSON object required')
        return body

    def hear(self, handler, selector, lock):
        content_type = handler.headers.get_content_type()
        error = None
        if content_type == 'application/json':
            body = self._json(handler)
            transcript = body.get('transcript')
            if not isinstance(transcript, str) or not transcript.strip() or len(transcript) > 4000:
                raise HTTPError(400, 'nonempty transcript required')
            transcript, source_input = ' '.join(transcript.split()), 'text'
        elif audio_kind(content_type):
            audio = handler.rfile.read(self._length(handler, MAX_AUDIO))
            try:
                check_audio(audio, content_type)
            except ValueError as exc:
                raise HTTPError(400, str(exc)) from None
            source_input = 'audio'
            transcript = None
            if self.transcriber is None:
                error = 'transcription unavailable'
            else:
                try:
                    transcript = ' '.join(self.transcriber.transcribe(audio, content_type).split())[:4000] or None
                    if transcript is None:
                        error = 'nothing heard'
                except Exception:
                    error = 'transcription unavailable'
        else:
            raise HTTPError(415, 'audio/wav, audio/mp4 or application/json required')
        with lock:
            return self.open_exchange(transcript, source_input, error, selector, lock)

    def pick(self, handler, selector, lock):
        body = self._json(handler)
        with lock:
            ex = self.current
            if ex is None or body.get('exchange_id') != ex['exchange_id']:
                raise HTTPError(404, 'no such exchange')
            slot = body.get('slot')
            if type(slot) is not int or not 1 <= slot <= len(ex['cards']):
                raise HTTPError(400, 'slot must be a card number')
            selector.tick()
            if ex['picked'] is not None:
                raise HTTPError(409, 'already picked', {'picked': ex['picked']})
            if ex['menu_id'] is not None and selector.menu_id == ex['menu_id'] and selector.active:
                selector.cancel(menu_id=ex['menu_id'])
            self._record(ex, ex['cards'][slot - 1], 'tap')
            return self.view(selector)

    # MARK: Exchanges

    def open_exchange(self, transcript, source_input, error, selector, lock):
        """Opens the rule cards as the active menu (call under `lock`; the AI step takes it again later)."""
        history = self.log.exchanges
        rules = offline_replies(transcript) if transcript else list(UNHEARD)
        texts = rank_with_history(merge_cards(rules, [], transcript or ''), transcript or '', history)
        # The last exchange's menu goes: the caregiver has said something new.
        old = self.current
        if old and old['menu_id'] is not None and selector.menu_id == old['menu_id']:
            selector.cancel(menu_id=old['menu_id'])
        selector.tick()
        if selector.active:
            # Someone else's menu (a Word Waves reply round) is open: show the cards, tap to pick.
            menu_id, responses = None, encode_responses(texts)
        else:
            menu_id, responses = selector.open_menu(texts).menu_id, selector.responses
        ai_pending = self.ryan is not None and transcript is not None
        ex = {
            'exchange_id': uuid.uuid4().hex, 'menu_id': menu_id, 'transcript': transcript,
            'heard': transcript is not None, 'input': source_input, 'source': 'rules', 'ai_pending': ai_pending,
            'error': error, 'picked': None, 'time': now_iso(), 'rules': rules,
            'cards': [{'slot': i + 1, 'code': r.code, 'text': r.text, 'source': 'rules'} for i, r in enumerate(responses)],
        }
        self.current = ex
        if ai_pending:
            context = context_lines(similar_exchanges(transcript, history))
            self.ai_runner(lambda: self._run_ai(ex['exchange_id'], transcript, context, selector, lock))
        return self.view(selector)

    def _run_ai(self, exchange_id, transcript, context, selector, lock):
        try:
            ai = self.ryan.suggest(transcript, context=context)
            if not isinstance(ai, list) or not all(isinstance(t, str) for t in ai):
                raise ValueError('AI returned no replies')
        except Exception:
            ai = None
        with lock:
            self.apply_ai(exchange_id, ai, selector)

    def apply_ai(self, exchange_id, ai, selector):
        """Swaps AI cards into the exchange's menu, but only while nobody has started breathing on it."""
        ex = self.current
        if ex is None or ex['exchange_id'] != exchange_id:
            return
        ex['ai_pending'] = False
        if ai is None:
            ex['error'] = 'ai unavailable'
            return
        if ex['picked'] is not None:
            return
        transcript = ex['transcript'] or ''
        merged = rank_with_history(merge_cards(ex['rules'], ai, transcript), transcript, self.log.exchanges)
        if [key(t) for t in merged] == [key(c['text']) for c in ex['cards']]:
            return
        if ex['menu_id'] is not None:
            selector.tick()
            untouched = (selector.menu_id == ex['menu_id'] and selector.phase == Phase.READY
                         and not selector.pattern and not selector.seen_events)
            if not untouched:
                return
            selector.cancel(menu_id=ex['menu_id'])
            ex['menu_id'] = selector.open_menu(merged).menu_id
            responses = selector.responses
        else:
            responses = encode_responses(merged)
        rule_keys = {key(t) for t in ex['rules']}
        ex['cards'] = [{'slot': i + 1, 'code': r.code, 'text': r.text,
                        'source': 'rules' if key(r.text) in rule_keys else 'ai'} for i, r in enumerate(responses)]
        if any(c['source'] == 'ai' for c in ex['cards']):
            ex['source'] = 'ai'

    def on_symbol_result(self, result):
        """Called (under the lock) with every `/symbol` answer: a confirmed conversation card is the patient's pick."""
        ex = self.current
        if ex is None or result.selected is None or ex['picked'] is not None or result.menu_id != ex['menu_id']:
            return
        card = next((c for c in ex['cards'] if c['text'] == result.selected), None)
        if card is not None:
            self._record(ex, card, 'breath')

    def _record(self, ex, card, via):
        ex['picked'] = {**card, 'via': via}
        entry = {'id': ex['exchange_id'], 'time': now_iso(), 'asked': ex['time'], 'partner': ex['transcript'],
                 'input': ex['input'], 'source': ex['source'],
                 'cards': [dict(c) for c in ex['cards']], 'picked': dict(ex['picked'])}
        try:
            self.log.append(entry)
        except OSError:
            ex['error'] = 'could not write the conversation log'
        if self.ryan is not None:
            try:
                self.ryan.confirmed(card['text'])
            except Exception:
                pass

    def view(self, selector):
        ex = self.current
        live = ex['menu_id'] is not None and selector.menu_id == ex['menu_id']
        if live:
            phase, pattern, candidate = selector.phase.value, selector.pattern, selector.candidate
        else:
            phase, pattern, candidate = ('completed' if ex['picked'] else 'inactive'), '', None
        return {
            'exchange_id': ex['exchange_id'], 'menu_id': ex['menu_id'], 'transcript': ex['transcript'],
            'heard': ex['heard'], 'input': ex['input'], 'source': ex['source'], 'ai_pending': ex['ai_pending'],
            'breath_pick': ex['menu_id'] is not None and ex['picked'] is None and live and selector.active,
            'phase': phase, 'pattern': pattern, 'candidate': candidate,
            'picked': ex['picked'], 'error': ex['error'],
            'cards': [dict(c) for c in ex['cards']],
            'responses': [{'code': c['code'], 'text': c['text']} for c in ex['cards']],
            'notice': NOTICE,
        }
