# flutter_realtime_demo

A Flutter chat client, with a small Dart server, that treats the live connection as a hint and REST as the source of truth. It is the companion demo for the article "WebSockets vs SSE vs polling in Flutter: choosing the right real-time strategy" (link to follow when it's published).

## What this demonstrates

- One `LiveChannel` interface with two transports, SSE over Dio and dart:io WebSocket, both behind the same reconnect logic
- Reconnect with exponential backoff and jitter, linear backoff on 429, and no retry on 401
- Backoff reset only after a connection has stayed up for 10 seconds, so a server that accepts and then closes straight away can't cause a tight reconnect loop
- An idle timeout on SSE that relies on the server's keepalive comments, and `pingInterval` on WebSocket
- A REST catch-up with an `after` cursor on every reconnect, merged by id so overlap is harmless. Only catch-up results move the cursor, so a sent or live message can't jump it past a gap, and the catch-up pages until a short page comes back.
- A fallback ladder in the bloc: no polling while the stream is up, every 3 seconds while waiting for a reply, and every 30 seconds when idle
- A bounded poll for a single outcome (a background job), with a poll limit and a check that ignores answers about an older job
- A server that can run with or without an SSE replay buffer, so you can see what `Last-Event-ID` does and doesn't do for you

## Structure

```
lib/
├── main.dart
├── data/
│   ├── chat_api.dart
│   └── chat_message.dart          (model and mergeById)
├── live/
│   ├── live_channel.dart          (interface and ReconnectingChannel)
│   ├── backoff.dart
│   ├── sse_parser.dart
│   ├── sse_channel.dart
│   └── ws_channel.dart
├── chat/
│   ├── chat_bloc.dart
│   ├── chat_event.dart            (part of chat_bloc.dart)
│   ├── chat_state.dart            (part of chat_bloc.dart)
│   └── chat_page.dart
└── jobs/
    └── job_cubit.dart
server/
├── bin/server.dart
└── lib/
    ├── chat_hub.dart
    └── handlers.dart
```

## Running it

Start the server first:

```bash
cd server
dart pub get
dart run bin/server.dart --bot
```

The flags:
- `--bot` posts a message every 8 seconds.
- `--no-replay` makes the SSE endpoint ignore `Last-Event-ID`, which is how a server built on plain pub/sub behaves.

Then run the app from the project root:

```bash
flutter pub get
flutter run
flutter run --dart-define=TRANSPORT=ws
```

The app connects to `http://10.0.2.2:8080` on the Android emulator and to `http://localhost:8080` on the iOS simulator. For a real device, pass `--dart-define=API_URL=http://<your-mac-ip>:8080`.

Cleartext HTTP is allowed only in the debug Android manifest. On iOS it's allowed only for local networking.

## Things to try

- Drop every live connection with `curl -X POST localhost:8080/admin/drop`. The badge goes to Connecting, then back to Live, and the catch-up fills any gap.
- Background the app for a minute while the bot is posting, then bring it back.
- Stop the server while you're waiting for a reply. The badge shows "Polling 3s" until the server comes back.
- Tap Start job to watch a bounded poll finish.

## Endpoints

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/messages?after=<id>` | Catch-up by cursor |
| POST | `/messages` | Send a message |
| GET | `/events` | SSE stream: `retry`, `id`, `event`, keepalive comments |
| GET | `/ws` | WebSocket stream |
| POST | `/jobs` | Start a background job |
| GET | `/jobs/<id>` | Job status |
| POST | `/admin/drop` | Close every live connection |

## Tests

```bash
flutter test
cd server && dart test
```

The client tests cover:
- The backoff curve.
- The SSE parser.
- The bloc's catch-up, dedupe and fallback ladder, driven by `fake_async`.
- A cursor that a sent message can't move past a gap, and paging through a long catch-up.
- Backoff that keeps growing against a server that accepts and then closes, and resets after a stable connection.
- Dio streamed responses: cancelling the subscription alone leaves the connection open, and only the `CancelToken` closes it.
- The bounded poll.
- Integration tests that run both transports against the real server in-process: drop, reconnect and recover.

## Not covered

- Authentication is left out. With the stream behind your normal Dio instance, the auth interceptor applies to SSE automatically.
- Flutter web isn't supported. Dio's browser adapter is built on XHR and buffers the whole response, so `ResponseType.stream` doesn't stream there.

## License

MIT
