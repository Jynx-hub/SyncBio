"""Speech-to-text for the Conversation tab: a small interface, OpenAI behind it on the Mac, a fake for tests and demos.

The phone records the caregiver and uploads the audio; only the Mac holds the OpenAI key. Nothing here logs audio
or text.
"""
from typing import Protocol

# tasks.md (Dec 4 review): context for the model, and the care words it should spell exactly.
HINT_PROMPT = ("A caregiver talking to a patient who can't speak; short questions about needs, comfort, food, drink, "
               "pain, family.")
CARE_WORDS = ('water', 'juice', 'nurse', 'pain', 'bathroom', 'blanket', 'tired', 'hungry', 'thirsty', 'cold', 'hot',
              'yes', 'no', 'doctor', 'family', 'medicine', 'sleep', 'help')
# Models that take `keywords` (through `extra_body`); others get the words folded into the prompt.
KEYWORD_MODELS = frozenset({'gpt-transcribe'})
DEFAULT_MODEL = 'gpt-transcribe'

WAV_TYPES = frozenset({'audio/wav', 'audio/x-wav', 'audio/wave', 'audio/vnd.wave'})
M4A_TYPES = frozenset({'audio/mp4', 'audio/m4a', 'audio/x-m4a'})


class Transcriber(Protocol):
    def transcribe(self, audio: bytes, content_type: str) -> str: ...


class FakeTranscriber:
    """Hears the same words every time (`--fake-transcript`): tests and a no-network demo."""

    def __init__(self, text):
        self.text = text
        self.calls = 0

    def transcribe(self, audio, content_type):
        self.calls += 1
        return self.text


class OpenAITranscriber:
    """`client` is the OpenAI client from Ryan's script, which reads the key from `.env` on the Mac."""

    def __init__(self, client, model=DEFAULT_MODEL):
        self.client = client
        self.model = model

    def request(self, audio, content_type):
        """The keyword arguments for `audio.transcriptions.create`."""
        kind = audio_kind(content_type)
        name = 'conversation.m4a' if kind == 'm4a' else 'conversation.wav'
        kwargs = {'model': self.model, 'file': (name, audio, content_type)}
        if self.model in KEYWORD_MODELS:
            kwargs['prompt'] = HINT_PROMPT
            kwargs['extra_body'] = {'keywords': list(CARE_WORDS)}
        else:
            kwargs['prompt'] = HINT_PROMPT + ' Words that may come up: ' + ', '.join(CARE_WORDS) + '.'
        return kwargs

    def transcribe(self, audio, content_type):
        result = self.client.with_options(timeout=15, max_retries=0).audio.transcriptions.create(
            **self.request(audio, content_type))
        text = result.text if hasattr(result, 'text') else result
        if not isinstance(text, str):
            raise ValueError('transcription returned no text')
        return ' '.join(text.split())


def audio_kind(content_type):
    """'wav', 'm4a', or None for anything else."""
    if content_type in WAV_TYPES:
        return 'wav'
    if content_type in M4A_TYPES:
        return 'm4a'
    return None


def check_audio(body, content_type):
    """Raises ValueError unless the bytes look like the declared type: RIFF/WAVE for WAV, `ftyp` for m4a."""
    kind = audio_kind(content_type)
    if kind == 'wav':
        ok = len(body) > 44 and body[:4] == b'RIFF' and body[8:12] == b'WAVE'
    elif kind == 'm4a':
        ok = len(body) > 12 and body[4:8] == b'ftyp'
    else:
        raise ValueError('unsupported audio type')
    if not ok:
        raise ValueError(f'body is not {kind} audio')
    return kind
