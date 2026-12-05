# Semantic reply optimization

The opt-in live AI adapter now uses Ryan's OpenAI client, microphone, transcription and conversation history with a new candidate-generation prompt. Ryan's original standalone script is unchanged. Steven's Morse mode and the Swift router are unchanged.

- Generate 6–8 possible utterances internally, cap the pool at 8 including pinned Yes/No for binary questions.
- Require short, relevant replies with model-reported grounded specificity and semantic intent/polarity labels.
- Batch candidate embeddings with text-embedding-3-small. Compare normalized vectors by cosine similarity, with a starting 0.88 redundancy threshold and exceptions for labeled opposing meanings.
- Rank by relevance (35%), diversity (30%), generality (25%) and brevity (10%). Model scores and the threshold are heuristics, not calibrated guarantees.
- Show four distinct strings mapped to the existing fixed two-symbol codes. When insufficient candidates survive, use explicit clarification/deferral/refusal/alternative utterances rather than fabricate specific preferences. These fallback phrases are not vector-ranked.
- A failed cloud request does not open a menu. Existing explicit confirmation remains required. Only confirmed replies enter the history.

Run `cd breathcode && python3 -m unittest discover -s tests -v`. 36 tests passed locally with mocked cloud calls and controlled vectors. Real embedding quality, question-type classification, latency and end-to-end Mac application behavior remain unvalidated. Use consenting demo participants only; no patient data. Live mode sends candidate utterances to OpenAI for embeddings as well as dialogue for generation. No persistent vector store or new dependencies.

For an opt-in live test, start `python3 breath_language_server.py --live-ai` with the existing environment and private API key. POST /suggest with a transcript, then arm the resulting menu in the Swift simulator. Inspect all four choices and measure response time across different question types. Do not claim semantic uniqueness is guaranteed.
