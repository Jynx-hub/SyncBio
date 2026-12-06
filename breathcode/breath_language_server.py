"""Loopback-only JSON bridge for Ryan (menus) and Steven (classified symbols).
Ryan's generator can be enabled explicitly; without it `/suggest` serves offline rule cards. `breathtalk live` relays menus to the phone's Word Waves game.
The phone's Conversation tab uses `/hear`, `/conversation` and `/pick` (conversation_server.py), on loopback or, with --phone-host, the tailnet.
"""
import argparse
from dataclasses import asdict
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import threading
from breath_language import ResponseSelector
from offline_replies import offline_replies
from ryan_adapter import RyanAdapter, DEFAULT_SCRIPT
from conversation import DEFAULT_LOG, ConversationLog
from conversation_server import ConversationRoutes
from transcriber import DEFAULT_MODEL, FakeTranscriber, OpenAITranscriber


def make_handler(selector, ryan=None, conversation=None, lock=None):
    # Loopback and the phone's address share one selector, each on its own thread.
    lock = lock or threading.Lock()
    ai_menu_id = None
    ai_transcript = None
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass  # don't log conversation text or menu data

        def send_json(self, data, status=200):
            payload = json.dumps(data, ensure_ascii=False).encode('utf-8')
            self.send_response(status)
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Cache-Control', 'no-store')
            self.send_header('Content-Length', str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

        def do_GET(self):
            if conversation is not None and self.path == '/conversation':
                return conversation.handle_get(self, selector, lock)
            with lock:
                self._get()

        def do_POST(self):
            if conversation is not None and self.path in ('/hear', '/pick'):
                return conversation.handle_post(self, selector, lock)  # transcribes outside the lock
            with lock:
                self._post()

        def _get(self):
            if self.path != '/state':
                return self.send_json({'error': 'not found'}, 404)
            result = selector.tick()
            output = {**asdict(result), 'responses': [asdict(r) for r in selector.responses]}
            # So a host polling for menus can show what the reply is to.
            if ai_menu_id is not None and result.menu_id == ai_menu_id:
                output['transcript'] = ai_transcript
            self.send_json(output)

        def _post(self):
            nonlocal ai_menu_id, ai_transcript
            if self.path not in ('/menu', '/symbol', '/cancel', '/suggest', '/listen'):
                return self.send_json({'error': 'not found'}, 404)
            if self.headers.get('Origin'):
                return self.send_json({'error': 'browser cross-origin requests not supported'}, 403)
            if self.headers.get_content_type() != 'application/json':
                return self.send_json({'error': 'application/json required'}, 415)
            try:
                size = int(self.headers.get('Content-Length', '0'))
                if not 0 < size <= 16384:
                    raise ValueError('invalid request size')
                body = json.loads(self.rfile.read(size))
                if not isinstance(body, dict):
                    raise ValueError('JSON object required')
                if self.path in ('/suggest', '/listen'):
                    if ryan is None and self.path == '/listen':
                        return self.send_json({'error': 'live AI is disabled'}, 503)
                    selector.tick()
                    if selector.active:
                        raise RuntimeError('menu already active; cancel or finish before replacing it')
                    if ryan is None:
                        # Offline rules: no network, best card first, at most four.
                        transcript = body['transcript']
                        if not isinstance(transcript, str) or not transcript.strip() or len(transcript) > 4000:
                            raise ValueError('nonempty transcript required')
                        transcript = transcript.strip()
                        replies, source = offline_replies(transcript), 'offline'
                    else:
                        try:
                            transcript = ryan.listen() if self.path == '/listen' else body['transcript']
                            replies = ryan.suggest(transcript)
                        except (KeyError, ValueError, TypeError):
                            raise ValueError('invalid transcript or AI response') from None
                        except Exception:
                            return self.send_json({'error': 'AI or microphone unavailable'}, 502)
                        source = 'ai'
                    result = selector.open_menu(replies)
                    ai_menu_id = result.menu_id
                    ai_transcript = transcript
                elif self.path == '/menu':
                    if not isinstance(body['responses'], list):
                        raise ValueError('responses must be a list')
                    result = selector.open_menu(body['responses'])
                elif self.path == '/cancel':
                    result = selector.cancel(menu_id=body['menu_id'])
                else:
                    # Explicit flags required; missing quality information never silently passes.
                    result = selector.feed(body['symbol'], menu_id=body['menu_id'],
                                           event_id=body['event_id'], uncertain=body['uncertain'],
                                           signal_ok=body['signal_ok'])
                    if conversation is not None:
                        conversation.on_symbol_result(result)
                output = asdict(result)
                if result.selected is not None and ryan is not None and result.menu_id == ai_menu_id:
                    ryan.confirmed(result.selected)
                if self.path in ('/suggest', '/listen'):
                    output['transcript'] = transcript
                    output['source'] = source
                if self.path in ('/menu', '/suggest', '/listen'):
                    output['responses'] = [asdict(r) for r in selector.responses]
                self.send_json(output)
            except RuntimeError as exc:
                self.send_json({'error': str(exc)}, 409)
            except (ValueError, KeyError, TypeError) as exc:
                self.send_json({'error': str(exc)}, 400)
    return Handler


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--port', type=int, default=8765)
    parser.add_argument('--live-ai', action='store_true', help='Enable Ryan cloud AI and microphone endpoints; demo participants must consent')
    parser.add_argument('--ryan-script', default=str(DEFAULT_SCRIPT))
    parser.add_argument('--phone-host', help='Also serve the phone on this address (the Mac\'s Tailscale IP, e.g. 100.81.217.63)')
    parser.add_argument('--force-any-host', action='store_true', help='Allow --phone-host 0.0.0.0 or :: (every network; unauthenticated)')
    parser.add_argument('--fake-transcript', help='Conversation tab: hear this text for every upload instead of calling OpenAI')
    parser.add_argument('--transcribe-model', default=DEFAULT_MODEL)
    parser.add_argument('--log', default=str(DEFAULT_LOG), help='Conversation log (JSON, local only; default is gitignored)')
    args = parser.parse_args()
    if args.phone_host in ('0.0.0.0', '::', '') and not args.force_any_host:
        parser.error('--phone-host must be one address (the Mac\'s Tailscale IP); 0.0.0.0 needs --force-any-host')
    ryan = None
    if args.live_ai:
        print('Live AI enabled: /suggest sends text and /listen sends microphone audio to OpenAI. Use consenting demo participants only.')
        ryan = RyanAdapter(args.ryan_script)
    if args.fake_transcript is not None:
        transcriber = FakeTranscriber(args.fake_transcript)
    elif ryan is not None:
        transcriber = OpenAITranscriber(ryan.namespace['client'], args.transcribe_model)
    else:
        transcriber = None
    log = ConversationLog(args.log)
    conversation = ConversationRoutes(log=log, transcriber=transcriber, ryan=ryan)
    lock = threading.Lock()
    handler = make_handler(ResponseSelector(), ryan, conversation, lock)
    server = HTTPServer(('127.0.0.1', args.port), handler)
    servers = [server]
    if args.phone_host:
        # A slow phone link must not hold its server thread forever.
        phone_handler = type('PhoneHandler', (handler,), {'timeout': 30})
        try:
            servers.append(HTTPServer((args.phone_host, server.server_port), phone_handler))
            print(f'Also serving the phone on http://{args.phone_host}:{server.server_port} (unauthenticated: tailnet only)')
        except OSError as exc:
            print(f'Warning: could not serve the phone on {args.phone_host} ({exc.strerror}); loopback only')
    hearing = 'fake transcript' if args.fake_transcript is not None else 'OpenAI' if transcriber else 'off (no --live-ai)'
    print(f'Conversation tab: transcription {hearing}; log {log.path} ({len(log.exchanges)} exchanges)')
    print(f'BreathCode V1 listening on http://127.0.0.1:{server.server_port}; Ctrl+C to stop', flush=True)
    for extra in servers[1:]:
        threading.Thread(target=extra.serve_forever, daemon=True).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        for s in servers:
            s.server_close()

if __name__ == '__main__':
    main()
