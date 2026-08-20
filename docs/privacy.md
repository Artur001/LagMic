# Privacy

LagMic processes microphone audio in memory on the local Windows PC. It has no network client, account system, advertising, analytics, or telemetry SDK. It does not record audio and never writes sample buffers, encoded audio, or transcripts to disk.

Local diagnostic logs contain UTC timestamps, component names, selected endpoint names, negotiated formats, route lifecycle and device-fault cleanup events, and a transport-counter summary when a route stops. They do not contain microphone samples or general keyboard input. Logs roll over at a small fixed size and old files are removed automatically.

Settings, user presets, and logs are stored under `%LOCALAPPDATA%\LagMic`. Removing that directory resets LagMic's local state. Built-in presets remain in the application directory.

Global press hotkeys use Windows registration for explicitly configured combinations. Hold-to-lag uses a narrowly scoped key-state hook for its configured key so LagMic can observe key-up; it does not store or log arbitrary keys.
