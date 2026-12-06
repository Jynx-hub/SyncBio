"""Loopback-only JSON bridge for Ryan (menus) and Steven (classified symbols).
Ryan's generator can be enabled explicitly; without it `/suggest` serves offline rule cards. `breathtalk live` relays menus to the phone's Word Waves game.
"""
import argparse
from dataclasses import asdict
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
from breath_language import ResponseSelector
from offline_replies import offline_replies
from ryan_adapter import RyanAdapter, DEFAULT_SCRIPT


def make_handler(selector, ryan=None):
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
            if self.path != '/state':
                return self.send_json({'error': 'not found'}, 404)
            result = selector.tick()
            output = {**asdict(result), 'responses': [asdict(r) for r in selector.responses]}
            # So a host polling for menus can show what the reply is to.
            if ai_menu_id is not None and result.menu_id == ai_menu_id:
                output['transcript'] = ai_transcript
            self.send_json(output)

        def do_POST(self):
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
    args = parser.parse_args()
    ryan = None
    if args.live_ai:
        print('Live AI enabled: /suggest sends text and /listen sends microphone audio to OpenAI. Use consenting demo participants only.')
        ryan = RyanAdapter(args.ryan_script)
    server = HTTPServer(('127.0.0.1', args.port), make_handler(ResponseSelector(), ryan))
    print(f'BreathCode V1 listening on http://127.0.0.1:{server.server_port}; Ctrl+C to stop')
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()

if __name__ == '__main__':
    main()
