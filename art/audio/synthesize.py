"""Skyline Scramble • original synth score and effects. Run with Python + NumPy + SciPy.

Tempo 160 BPM in 4/4. Exactly 32 bars, including wrapped delay/reverb tails.
All patches are oscillator or noise based. No samples or external recordings.
"""
from pathlib import Path
import wave
import numpy as np
from scipy.signal import butter, sosfilt

OUT = Path(__file__).resolve().parents[2] / "game" / "audio"
OUT.mkdir(parents=True, exist_ok=True)
RATE = 32000
SIXTEENTH = RATE * 60 // (160 * 4)
BAR = 16 * SIXTEENTH
N = BAR * 32
TAU = 2 * np.pi
random = np.random.default_rng(139)
sin, exp = np.sin, np.exp


def wavefile(name, data, peak=.82):
    data = data / np.max(np.abs(data)) * peak
    packed = (np.clip(data, -.999, .999) * 32767).round().astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as file:
        file.setnchannels(1 if data.ndim == 1 else data.shape[1])
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes(packed.tobytes())
    print(name, "duration", round(len(data)/RATE,3), "rms", round(10*np.log10(np.mean(data**2)),2))


def timeline(sec):
    return np.arange(int(round(RATE * sec))) / RATE


def envelope(t, attack=.003, release=.03):
    return np.minimum(1,t/attack) * np.minimum(1,(t[-1] - t) / release)


def noise(t, lo, hi):
    b = butter(2, (lo,hi), fs=RATE, btype="bandpass", output="sos")
    n = sosfilt(b,random.standard_normal(len(t)))
    return n / np.std(n)


def hz(note):
    return 440.0 * 2**((note-69)/12)


def chirp(t, start, end, k):
    return TAU * (end*t + (start-end) * (1-exp(-k*t)) / k)


def patch(inst, midi, length):
    """Play one of the six melodic patches. Length is the gate in seconds."""
    tail = {"lead":.08, "keys":.14, "pluck":.24, "bell":.35, "bass":.022, "pad":.22}[inst]
    t = timeline(length+tail)
    a = TAU*hz(midi)*t
    if inst == "keys":
        phase = a + .65 * sin(a*2.002) * exp(-t*12)
        x = sin(phase) + .3 * sin(a*2.006) + .13 * sin(a*3.01)
        x *= .35 + .65*exp(-t*7)
    elif inst == "bass":
        phase = a + .37 * (1-exp(-t*110))
        x = np.tanh(1.65 * (sin(phase) + .44 * sin(2*phase) + .18 * sin(3*phase)))
        x *= .6+.4*exp(-t*10)
    elif inst == "pluck":
        x = (sin(a) + .29 * sin(a*3.012) + .22*sin(a*2.004)) * exp(-t*11)
    elif inst == "bell":
        x = (.83*sin(a + .57*exp(-t*10)*sin(a*2.004)) + .26*sin(a*2.006) + .11*sin(a*4.98)*exp(-t*16))*exp(-t*4)
    elif inst == "lead":
        # Two soft pulse voices, a little upward scoop and late vibrato.
        p = a - .43 * (1-exp(-t*110)) + .18 * sin(33*t)*np.minimum(1,t*4)
        x = .78*sin(p) + .19*sin(p*1.004) + .26*sin(p*2) + .20*sin(p*3) + .06*sin(p*5)
        x *= .62+.38*exp(-t*14)
    else:
        x = .41*sin(a*.994) + .48*sin(a*1.005) + .3*sin(2*a)
    x *= np.minimum(1,t/(.077 if inst == "pad" else .004))
    x *= np.exp(-4.3*np.maximum(0,t-length)/tail)
    return x * envelope(t,.001,.01)


def mix(dst, audio, start, gain, pan=0.0):
    """Circular buffer prevents a seam and preserves the last beat's reverb."""
    start = int(round(start)) % len(dst)
    x = audio * gain
    if dst.ndim == 2:
        x = x[:,None]*np.sqrt([1-pan,1+pan])
    cut = min(len(x),len(dst)-start)
    dst[start:start+cut] += x[:cut]
    dst[:len(x)-cut] += x[cut:]


def drums():
    t = timeline(.30)
    kick = sin(chirp(t,205,51,41))*exp(-t*13.5) + .16*noise(t,1500,5000)*exp(-t*190)
    snare = noise(t,950,8500)*.31 * exp(-t*24) + .59*sin(chirp(t,270,186,64))*exp(-t*23)
    clap = noise(t,950,3900)*sum(exp(-np.abs(t-off)*310) for off in [.001,.011,.021,.035])
    hats = noise(t,5400,13800)
    tom = sin(chirp(t,179,119,26))*exp(-t*16)
    return [x * envelope(t,.0005,.033) for x in (kick,snare,clap,hats*exp(-t*59),hats*exp(-t*13),tom)]


CHORDS = {
    "G": (31,[54,57,59,62]),  # Gmaj9
    "A": (33,[55,57,61,64]),
    "F": (30,[52,57,61,66]),
    "B": (35,[54,57,62,66]),
    "E": (28,[55,59,62,66]),
    "D": (38,[54,57,61,64]),
    "7": (38,[54,57,60,64]),
    "C": (37,[52,55,57,61]),
}
HARMONY = "GAFBEAD7" + "GAFBEADD" + "GC FBGAD7".replace(" ","") + "GAFBEAD7"
# Event triples: sixteenth, MIDI note, gate duration. Each line is one bar.
THEME = [
    [(0,71,2),(3,74,2),(6,76,3),(11,74,1),(12,71,2)],
    [(0,69,4),(6,73,2),(9,76,2),(12,73,3)],
    [(0,69,2),(3,73,2),(6,74,3),(10,73,1),(12,69,2),(14,66,1)],
    [(1,66,3),(4,71,4),(10,69,2),(12,66,2)],
    [(0,67,3),(4,71,1),(6,74,3),(11,76,2),(14,79,1)],
    [(0,76,5),(7,73,2),(10,69,2),(12,73,3)],
    [(0,74,6),(8,69,2),(11,66,3)],
    [(2,64,2),(5,66,2),(8,69,2),(12,72,3)]
]
CHORUS = [
    [(0,74,2),(3,74,2),(6,79,3),(10,78,2),(12,74,2)],
    [(0,76,4),(6,73,2),(8,69,3),(13,73,2)],
    [(0,76,2),(3,78,3),(7,81,3),(10,78,2),(12,76,2)],
    [(0,74,4),(5,71,3),(9,73,2),(12,74,3)],
    [(0,76,3),(4,74,2),(7,71,2),(10,74,3),(14,76,1)],
    [(0,73,5),(6,69,2),(9,73,2),(12,76,2)],
    [(0,78,4),(6,76,2),(8,74,6)],
    [(2,69,2),(5,71,2),(8,73,2),(11,74,4)]
]


def score():
    x = np.zeros((N,2))
    melody = np.zeros_like(x)
    kick, snare, clap, hat, open_hat, tom = drums()

    def note(inst, pitch, when, gate, gain, pan=0.0, buf=x):
        synth = patch(inst, pitch, gate*SIXTEENTH/RATE)
        mix(buf, synth, origin+when*SIXTEENTH, gain, pan)

    for bar, chord in enumerate(HARMONY):
        part, idx = divmod(bar,8)
        origin = bar*BAR
        bass, voicing = CHORDS[chord]
        bridge = part == 2
        light = bridge and idx < 4
        refrain = part == 1 or part == 3
        fill = idx in [3,7]

        for beat in ([0,10] if light else [0,4,8,12] if refrain else [0,6,8,11]):
            mix(x,kick,origin+beat*SIXTEENTH,.41)
        for beat in ([8] if light else [4,12]):
            mix(x,snare,origin+beat*SIXTEENTH,.29)
            mix(x,clap,origin+beat*SIXTEENTH-63,.11 if refrain else .064,.24)
        for beat in range(0,16,2):
            wide = beat%4==2 and refrain
            mix(x,open_hat if wide else hat,origin+beat*SIXTEENTH,.035 if beat%4==2 else .017,-.28)
        if fill:
            for beat,sound in [(13,snare),(14,tom),(15,tom if idx==7 else snare)]:
                mix(x,sound,origin+beat*SIXTEENTH,.11+(beat-13)*.046, (beat-14)*.34)
        if idx == 7:
            t = timeline(1.15)
            sweep = noise(t,2200,9000)*sin(np.linspace(0,np.pi,len(t)))**2
            mix(x,sweep,origin+7*SIXTEENTH,.042,-.3)

        # Bouncy bass anticipates the next root on turnarounds.
        bline = [(0,0,3),(4,12,1),(6,7,2),(8,0,3),(12,12,2),(15,7,1)]
        if light: bline = [(0,0,5),(7,7,2),(10,12,3)]
        if refrain: bline = [(0,0,1.6),(2,12,1.7),(5,0,1.3),(7,7,1),(8,0,1.5),(10,12,2),(13,7,2)]
        for at,interval,gate in bline:
            if fill and at>=13: continue
            note("bass",bass+interval,at,gate,.195)
        if fill:
            nxt = CHORDS[HARMONY[(bar+1)%32]][0]
            note("bass",nxt-1,14,1.6,.18)
        for k, pitch in enumerate(voicing):
            for at in ([0,7,12] if bridge else [2,6,10,14] if refrain else [0,3,6,10,14]):
                note("keys",pitch,at+k*.032,1.18 if not bridge else 2.28,.061 if at%4==2 else .048,(k-1.5)*.35)
            if refrain or light: note("pad",pitch,0,14,.026,(-1)**k*.7)
        if not light:
            for k, at in enumerate([2,5,9,11,14]):
                pitch = voicing[[0,1,3,2,1][k]]+12
                note("pluck",pitch,at,1,.039,.48 if k%2==0 else -.48)

        motif = (CHORUS if refrain else THEME)[idx]
        if bar == 31: motif = [(0,74,3),(5,72,2),(8,69,2),(11,66,1),(14,69,1)]
        if bridge: motif = THEME[idx][::2] if light else CHORUS[idx]
        for p,(at,pitch,gate) in enumerate(motif):
            note("bell" if bridge else "lead",pitch,at,gate*.93,.148 if bridge else .12,-.05,melody)
            if refrain: note("bell",pitch-12,at,gate,.061,.25,melody)
            if part == 3 and p == 0: note("bell",pitch+12,at,gate*.82,.037,-.36,melody)
        if light:
            for at, p in [(9,0),(11,1),(13,2),(14,3)]:
                note("pluck",voicing[p]+12,at,1,.079,.36,melody)
    melody += np.roll(melody[:,::-1],3*SIXTEENTH,axis=0)*.18 + np.roll(melody,6*SIXTEENTH,axis=0)*.068
    for d in (1871,2867,4789,7169):
        melody += np.roll(melody[:,::-1],d,axis=0)*.046
    x += melody
    x -= x.mean(axis=0)
    # Gentle soft limiting, retaining transients for small laptop speakers.
    wavefile("skyline",np.tanh(x*1.24),.85)


def effects():
    def ding(name, length, notes, instrument="bell", percussion=False):
        sig = np.zeros(round(length*RATE))
        for at,pitch,gate,gain in notes:
            x = patch(instrument,pitch,gate)
            i = int(at*RATE)
            sig[i:i+len(x)] += x[:len(sig)-i]*gain
        if percussion:
            kick, snare, clap, _, _, _ = drums()
            mix(sig,kick,0,.42)
            mix(sig,snare,.142*RATE,.29)
            mix(sig,clap,.159*RATE,.16)
        wavefile(name,sig*envelope(timeline(length),.001,.05))

    ding("click",.109,[(0,81,.018,1),(.029,86,.012,.72)],"pluck")
    # Double pea-whistle with a little wind noise for countdown.
    for name,secs,freq in [("tick",.136,960),("go",.384,1350)]:
        t = timeline(secs)
        p = chirp(t,freq*.73,freq,110) + .23*sin(TAU*22*t)
        sig = sin(p) + .56*sin(1.024*p) + .16*sin(2*p)+.036*noise(t,1000,3900)
        wavefile(name, sig*envelope(t,.007,secs*.5),.76)

    for key, secs, start, end, cutoff in [("swing",.155,690,150,3100), ("throw",.36,980,88,2000)]:
        t = timeline(secs)
        x = (noise(t,280,cutoff)*.22+noise(t,110,550)*.36 + sin(chirp(t,start,end,10))*.27)
        wavefile(key,x*sin(np.linspace(0,np.pi,len(x)))**2.1)
    for key, secs, freq, rate in [("land",.19,78,22),("hit",.205,120,21),("heavy",.351,61,13)]:
        t = timeline(secs)
        body = sin(chirp(t,295,freq,62)) * exp(-t*rate)
        texture = noise(t,190,1000)*.36*exp(-t*rate*1.05)
        snap = noise(t,1100,6600)*.42*exp(-t*68)
        if key == "land": snap *= .26
        if key == "heavy": body += .42*sin(chirp(t,190,47,29))*exp(-t*8)
        sig = np.tanh((body+texture+snap)*1.6)
        wavefile(key,sig*envelope(t,.0008,.03))
    for key, secs, f1, f2 in [("jump",.253,210,630),("grab",.192,790,220),("out",.87,915,89)]:
        t = timeline(secs)
        p = chirp(t,f1,f2,2.58/secs) + (1.41 if key == "out" else .22)*sin(TAU*10*t)
        sig = sin(p) + .27*sin(2*p)
        if key == "grab":
            sig += noise(t,440,1850)*.62*exp(-t*29)
        wavefile(key,sig*exp(-t*1.51/secs)*envelope(t,.004,secs*.25))
    ding("win",1.65,[(0,74,.13,.8),(.13,78,.14,.85),(.26,81,.14,.9),(.4,86,.2,1),(.68,81,.08,.9),(.81,86,.45,.95),(.81,78,.4,.7),(.81,74,.42,.67)],"lead",True)
    ding("lose",1.52,[(0,71,.17,.98),(.17,69,.18,.82),(.39,66,.18,.82),(.68,62,.44,.84),(.69,59,.44,.62)],"keys")


if __name__ == "__main__":
    score()
    effects()
