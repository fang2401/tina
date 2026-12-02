# Tina built-in typing sounds

Every WAV in `Keyboard/` and `Mouse/` is an original Tina synthesis dedicated
to the public domain under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
No third-party recordings, samples, or audio code were used. The two manifests
select keyboard and mouse sounds from one built-in family so the two channels
can be mixed with independently imported packs.

The source is `Tools/generate-typing-sounds.py`: seeded noise plus damped
oscillators with distinct keyboard and mouse resonances, rendered as 48 kHz
mono 16-bit PCM. From the repository root, regenerate the files with
`python3 Tools/generate-typing-sounds.py` (Python standard library only; not
used by the app or needed to play the bundled sounds).
