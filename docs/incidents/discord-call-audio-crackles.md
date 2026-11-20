# Discord call audio crackles

## Overview

In November 2026 the audio of Discord calls crackled on the workstation, most of all while
watching a screen share, while Spotify, playing at the same time through the same output, stayed
clean. The voices received from the network were
intact: Discord reported almost no lost packet and only 3 to 27 concealed frames out of about
12,700. The playback side was not: in one 10-second window the Discord playout thread was served
974 times instead of 1000, and each missed period left a gap in the sound.

Affected configuration:

| Component | Version |
| --- | --- |
| Discord | 1.0.168 |
| PipeWire | 1.6.9, with the PulseAudio server `pipewire-pulse` |
| Load | Discord at 164 % of a core and a Nix evaluation running, or Discord decoding a watched AV1 stream on the CPU |

Cause: the Discord main process sets `PULSE_LATENCY_MSEC=30` before loading its audio code.
libpulse turns it into a 30 ms target buffer with `PA_STREAM_ADJUST_LATENCY`, and `pipewire-pulse`
gives the call playback stream a latency of `360/48000`, 7.5 ms. PipeWire runs the whole graph at
the smallest period an active stream asks for, rounded down to a power of two, so the driver ran at
256 samples, 5.3 ms, instead of the default 1024. Under load the graph missed that deadline, and
the driver counted thousands of errors within an hour. Watching a stream adds that load: Discord
cannot open its hardware decoder for the stream and decodes it on the CPU. Spotify asks for
`8192/44100`, 186 ms of buffer, and absorbed the same delays.

Resolution: `modules/hardware/audio.nix` adds a `pipewire-pulse` rule that gives every stream of
the Discord binary, `application.process.binary` equal to `.Discord-wrapped`, a floor of 1024
samples for both the quantum and the request size. The client name cannot be used: the call
streams are named `WEBRTC VoiceEngine`, a first rule on names starting with `discord` missed
them. The stock configuration of PipeWire uses the same rule for
speech-dispatcher, which also asks for too small a latency and underruns. The call gains about
15 ms of latency.

## How to verify the fix

1. Restart the PulseAudio server of PipeWire, which reads its rules only at start, then restart
   Discord.

   ```bash
   systemctl --user restart pipewire-pulse
   ```

2. During a call, read the latency of the Discord streams and the period of the graph. The Discord
   streams must show at least `1024` in the `QUANT` column, and the output device must no longer run
   at `256`.

   ```bash
   pw-top -b -n 2 | grep -E 'QUANT|WEBRTC|alsa_output|alsa_input'
   ```

3. Read the playout statistics of Discord. Each line must show close to 1000 callbacks.

   ```bash
   grep -a 'PLAY: 10000msec' ~/.config/discord/logs/discord-webrtc_0 | tail -n 6
   ```

## Reference

| Source | Content |
| --- | --- |
| `share/pipewire/pipewire-pulse.conf` of PipeWire 1.6.9 | `pulse.rules`, and the speech-dispatcher rule with `pulse.min.req` and `pulse.min.quantum` |
| [Discord stream audio restarts](discord-stream-audio-restarts.md) | Where `PULSE_LATENCY_MSEC=30` was found in the Discord code |
