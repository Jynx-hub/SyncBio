"""Connect Ryan's original script to BreathCode without changing his source.

Only instantiated in opt-in cloud mode. No credentials or audio are saved here.
"""
from pathlib import Path
import re
import runpy
from breath_language import encode_responses

DEFAULT_SCRIPT = Path(__file__).resolve().parent.parent / 'speech_to_text_prediction'


class RyanAdapter:
    def __init__(self, script=DEFAULT_SCRIPT, *, namespace=None):
        self.namespace = (runpy.run_path(str(script), run_name='ryan_reply_assist')
                          if namespace is None else namespace)

    def listen(self):
        """Ryan's eight-second microphone capture and cloud transcription."""
        return self.namespace['transcribe_audio'](self.namespace['record_audio']())

    def suggest(self, transcript):
        if not isinstance(transcript, str) or not transcript.strip():
            raise ValueError('nonempty transcript required')
        transcript = transcript.strip()
        if len(transcript) > 4000:
            raise ValueError('transcript too long')
        self.namespace['history'].append('Other speaker: ' + transcript)
        replies = self.namespace['predict_responses']()
        if not isinstance(replies, list) or not all(isinstance(x, str) for x in replies):
            raise ValueError('Ryan response generator must return a list of strings')
        # Ryan always prepends Yes/No. Do not waste the first two slots on them
        # for explicit alternatives or clearly open questions.
        question = transcript.casefold().strip()
        open_ended = bool(re.search(r'\bor\b', question) or re.match(r'^(what|which|who|where|when|why|how|tell me|describe)\b', question))
        if open_ended:
            relevant = [x for x in replies if x.strip().casefold().rstrip('.!?').strip() not in ('yes', 'no')]
            if relevant:
                replies = relevant
        return [card.text for card in encode_responses(replies)]

    def confirmed(self, text):
        # Never add previews, rejects, or unconfirmed AI suggestions to history.
        self.namespace['history'].append('User: ' + text)
