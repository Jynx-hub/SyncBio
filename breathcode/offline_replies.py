"""Offline reply cards: small explicit rules, no network, best card first, at most four.

Codes are assigned in list order, so the first card gets the quickest pattern.
Not a clinical or general language model.
"""
import re

LIMIT = 4
YES_NO = re.compile(r'^(are|is|do|did|does|can|could|would|will|have|has|should|shall)\b')
HOW_ARE_YOU = re.compile(r'\b(how are you|how do you feel|how are you feeling)\b')
NEEDS = re.compile(r'^(what|anything)\b.*\b(need|want|like)\b')
# Leading words that frame the offer rather than name an option ("would you like some ...").
LEAD = re.compile(r'^(?:(?:do|would|will|could|can|did)\s+you\s+(?:want|like|prefer|need)(?:\s+to\s+have)?'
                  r'|(?:are|is)\s+(?:you|it|that|this)|you\s+want|which\s+(?:one|would you like|do you want)?|what\s+about)\s+', re.I)
ARTICLE = re.compile(r'^(?:some|a|an|the|more|any)\s+')


def _clean(question):
    return ' '.join(question.split()).strip().casefold().rstrip('?.!').strip()


def alternatives(question):
    """'Would you like water or juice?' -> ['water', 'juice']; [] when nothing is offered."""
    q = _clean(question)
    if not re.search(r'\bor\b', q):
        return []
    q = LEAD.sub('', q)
    parts = [p.strip() for p in re.split(r',|\bor\b', q)]
    options = []
    for part in parts:
        part = ARTICLE.sub('', part).strip()
        if part and part not in options and len(part.split()) <= 3:
            options.append(part)
    return options if len(options) >= 2 else []


def is_yes_no(question):
    q = _clean(question)
    return bool(YES_NO.match(q)) and not alternatives(question)


def _fill(cards, extras):
    seen = {c.casefold().rstrip('.!?') for c in cards}
    for text in extras:
        if len(cards) >= LIMIT:
            break
        if text.casefold().rstrip('.!?') not in seen:
            cards.append(text)
            seen.add(text.casefold().rstrip('.!?'))
    return cards[:LIMIT]


def offline_replies(question):
    """At most four distinct nonblank replies, best first."""
    if not isinstance(question, str):
        raise ValueError('question must be a string')
    q = _clean(question)
    options = alternatives(question)
    if options:
        cards = [f'{o[:1].upper()}{o[1:]}, please.' for o in options[:LIMIT - 1]]
        return _fill(cards, ['Neither, thank you.', 'Something else.'])
    if HOW_ARE_YOU.search(q):
        return ['I feel good.', 'I am uncomfortable.', 'I am tired.', 'I want to explain.']
    if YES_NO.match(q):
        return ['Yes.', 'No.', 'I am not sure.', 'Please repeat.']
    if NEEDS.match(q):
        return ['I need water.', 'I am in pain.', 'I need the bathroom.', 'Something else.']
    return ['I need water.', 'I need assistance.', 'Please repeat.', 'I want to explain.']


def rank_offered(replies, question):
    """Move cards naming an offered option to the front (in the order asked); Yes/No lead a yes/no question."""
    options = alternatives(question)
    def words(text):
        return set(re.findall(r"[a-z']+", text.casefold()))
    if options:
        front = []
        for option in options:
            for text in replies:
                if text not in front and set(option.split()) <= words(text):
                    front.append(text)
                    break
        return front + [t for t in replies if t not in front]
    if is_yes_no(question):
        yes_no = [t for t in replies if t.strip().casefold().rstrip('.!?').strip() in ('yes', 'no')]
        yes_no.sort(key=lambda t: t.strip().casefold().startswith('no'))
        return yes_no + [t for t in replies if t not in yes_no]
    return list(replies)
