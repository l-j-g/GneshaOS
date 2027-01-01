# Dictation

The CF-FV1's **変換** key immediately right of Space (reported by Sway as
`XF86Tools`) toggles recording. Press once, speak, then press again.
**Shift+変換** cancels without typing. 無変換 remains Escape and かな remains
Right Alt.

Voxtype transcribes locally with Whisper on the Iris Xe GPU through Vulkan,
then OpenScale's `deepseek/deepseek-v4.1-flash` model cleans punctuation,
grammar and filler words. Text is sent to OpenScale's API using the credential
in `~/.config/fish/conf.d/openscale.fish`; it is typed into the focused app and
never automatically submitted. Keep the destination focused until typing
finishes. Voxtype pastes the result and keeps a clipboard fallback. If
cleanup fails or takes over 25 seconds, it uses the original transcription.
Review model output before sending it.

Preferences are in `home/variables.nix`, under `dictation`. The defaults
are English `base.en` speech recognition and OpenScale
`deepseek/deepseek-v4.1-flash` cleanup. GPU transcription keeps the CF-FV1's
CPU work limited to speech recognition while using the hosted cleanup model.

After an explicitly approved system/Home Manager activation, the first
session start downloads the speech model into user-owned storage. Allow
network access for that first start. Desktop notifications indicate start
and stop; the optional Voxtype waveform OSD is disabled because the packaged
daemon does not include an OSD frontend.
The microphone's existing mute state is respected; unmute it with the
microphone mute key or the audio controls before dictating.

Check readiness:

```sh
systemctl --user status voxtype
journalctl --user -u voxtype -n 50
voxtype setup check
```

Both NixOS activation (keyd remapping) and Home Manager activation (the
dictation service and Sway binding) are needed. Builds alone do not install
the binding. First test in an empty editor with a short sentence, then test
cancellation and a sentence containing a question: cleanup should preserve
the question rather than answer it.
