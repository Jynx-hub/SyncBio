"""Offline or opt-in Ryan AI demo. Run: python3 reply_assist_v1.py [--live-ai].
Keyboard symbols simulate the detector; they are NOT actual breath input.
"""
import argparse
import re
import uuid
from breath_language import ResponseSelector
from ryan_adapter import RyanAdapter, DEFAULT_SCRIPT


def offline_replies(question):
    """Small explicit demo vocabulary, not a clinical or general language model."""
    q = question.strip().casefold().rstrip('?.!')
    if re.search(r'\bwater\s+or\s+juice\b', q):
        return ['Water, please.', 'Juice, please.', 'Neither, thank you.', 'Something else.']
    if re.search(r'\b(how are you|how do you feel|how are you feeling)\b', q):
        return ['I feel good.', 'I am uncomfortable.', 'I am tired.', 'I want to explain.']
    if re.match(r'^(are|is|do|did|does|can|could|would|will|have|has)\b', q):
        return ['Yes.', 'No.', 'I am not sure.', 'Please repeat.']
    return ['I need water.', 'I need assistance.', 'Please repeat.', 'I want to explain.']


def demo_select(responses):
    selector = ResponseSelector()
    menu = selector.open_menu(responses)
    print('\nResponse cards (simulated detector input):')
    for card in selector.responses:
        print(f'  {card.code}  {card.text}')
    while selector.active:
        command = input('Input . or - (X cancels): ').strip().lower()
        if command == 'x':
            selector.cancel(menu_id=menu.menu_id)
            return None
        if command not in ('.', '-'):
            print('Enter a single dot or dash, or X.')
            continue
        result = selector.feed(command, menu_id=menu.menu_id, event_id=uuid.uuid4().hex)
        if result.event == 'candidate_ready':
            print(f'Preview: {result.candidate}\n  . = confirm; - = reject and retry')
        elif result.event == 'symbol_received':
            print(f'Pattern: {result.pattern}_')
        elif result.selected is not None:
            return result.selected
        else:
            print(result.event)
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--live-ai', action='store_true', help='Enable Ryan’s cloud AI and optional microphone')
    parser.add_argument('--ryan', nargs='?', const=str(DEFAULT_SCRIPT), help='Enable cloud mode with the original Ryan script')
    args = parser.parse_args()
    ryan = None
    if args.live_ai or args.ryan:
        print('Cloud mode sends conversation text and optional microphone audio to OpenAI. Use consenting demo participants only.')
        if input('Enable cloud mode? [y/N] ').strip().lower() != 'y':
            return
        ryan = RyanAdapter(args.ryan or DEFAULT_SCRIPT)
    print('BreathCode V1 | simulated detector input; no wearable connected')
    while True:
        question = input('\nCaregiver question (Q quits' + (', Enter records audio' if ryan else '') + '): ').strip()
        if question.lower() == 'q':
            return
        if not question and ryan:
            try:
                question = ryan.listen().strip()
                print('Heard:', question)
            except Exception:
                print('Transcription unavailable; type the question instead.')
                continue
        if not question:
            continue
        responses = offline_replies(question)
        if ryan:
            try:
                responses = ryan.suggest(question)
                print('Source: Ryan live AI')
            except Exception:
                print('Cloud suggestions unavailable; using offline demo responses.')
        selected = demo_select(responses)
        if selected is not None:
            print('CONFIRMED:', selected)
            if ryan:
                ryan.confirmed(selected)

if __name__ == '__main__':
    main()
