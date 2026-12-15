"""Make a custom MCPD officer voice line with the speech synthesiser Windows ships with, then run it
through a police radio filter so it sits with the stock metrocop clips.

    python make_voice.py "That's it. I've had enough of you!" mcpd_thatsit

Writes sound/npc_grigori_brother/<name>.wav (22.05 kHz, 16 bit, mono).
"""
import os, subprocess, sys, tempfile, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "sound", "npc_grigori_brother")
RATE = 22050


def speak(text, path, voice="Microsoft David Desktop", rate=1):
    script = (
        "Add-Type -AssemblyName System.Speech; "
        "$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; "
        f"$s.SelectVoice('{voice}'); $s.Rate = {rate}; "
        "$f = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(22050, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono); "
        f"$s.SetOutputToWaveFile('{path}', $f); $s.Speak('{text.replace(chr(39), chr(39) * 2)}'); $s.Dispose()"
    )
    subprocess.run(["powershell", "-NoProfile", "-Command", script], check=True)


def radio(x, rng):
    """narrow band, a little grit, a squelch at each end"""
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / RATE)
    band = np.clip((f - 260) / 160, 0, 1) * np.clip((3600 - f) / 500, 0, 1)
    x = np.fft.irfft(spec * band, n)
    x = x / (np.abs(x).max() + 1e-9)
    x = np.tanh(x * 2.6) * 0.8                                           # push it into the radio compressor
    x = np.round(x * 90) / 90                                            # a little bit crushing
    x += rng.normal(0, 0.012, n)
    lead = rng.normal(0, 0.05, int(RATE * 0.05)) * np.linspace(1, 0.2, int(RATE * 0.05))
    tail = rng.normal(0, 0.05, int(RATE * 0.09)) * np.linspace(0.8, 0, int(RATE * 0.09))
    return np.concatenate([lead, x, tail])


def main():
    text, name = sys.argv[1], sys.argv[2]
    tmp = os.path.join(tempfile.gettempdir(), "tbmg_voice.wav")
    speak(text, tmp)
    with wave.open(tmp) as w:
        data = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(float) / 32768
    out = radio(data, np.random.default_rng(11))
    out = out / (np.abs(out).max() + 1e-9) * 0.92
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((out * 32767).astype(np.int16).tobytes())
    print("wrote", path, round(len(out) / RATE, 2), "seconds")


if __name__ == "__main__":
    main()
