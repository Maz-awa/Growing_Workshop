"""生成游戏内合成音效（WAV 16-bit 单声道 44.1kHz）。

用法：python gen_sound_effects.py [输出目录]
默认输出到仓库的 _Project/Arts/sounds/sfx/。
AudioManager 会递归扫描 res://_Project/Arts/sounds 下的 .wav，key = 文件名（去扩展名），
所以脚本里给的文件名就是 play_sfx(&"key") 用的 key。
"""
import math
import os
import random
import struct
import sys
import wave

RATE = 44100
OUT_DIR = (sys.argv[1] if len(sys.argv) > 1
           else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'sounds', 'sfx'))
OUT_DIR = os.path.abspath(OUT_DIR)


def _env(t, dur, attack=0.005, release=None):
    if t < attack:
        return t / attack
    r = dur - t
    if r < 0:
        return 0.0
    rel = release if release is not None else dur * 0.6
    if rel <= 0:
        return 0.0
    return max(0.0, min(1.0, r / rel))


def _render(samples):
    peak = max(1e-6, max(abs(s) for s in samples))
    scale = 0.85 / peak
    out = bytearray()
    for s in samples:
        v = int(max(-1.0, min(1.0, s * scale)) * 32767)
        out += struct.pack('<h', v)
    return out


def _save(name, samples):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name + '.wav')
    data = _render(samples)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)
    print('saved', name + '.wav', len(samples) / RATE, 's')


def _sweep(dur, f0, f1, wave_fn=None, decay=3.0, noise=0.0, vibrato=0.0, vibrato_hz=0.0):
    n = int(dur * RATE)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / RATE
        k = t / dur
        f = f0 + (f1 - f0) * k
        if vibrato > 0:
            f *= 1.0 + vibrato * math.sin(2 * math.pi * vibrato_hz * t)
        ph += 2 * math.pi * f / RATE
        v = math.sin(ph)
        if wave_fn is not None:
            v = wave_fn(ph)
        e = math.exp(-decay * k) * _env(t, dur)
        s = v * e + (random.uniform(-1, 1) * noise * e)
        out.append(s)
    return out


def _noise_burst(dur, decay=4.0, low=0.0, tone=None, tone_amp=0.0):
    n = int(dur * RATE)
    out = []
    ph = 0.0
    lp = 0.0
    for i in range(n):
        t = i / RATE
        k = t / dur
        e = math.exp(-decay * k) * _env(t, dur)
        nz = random.uniform(-1, 1)
        lp += (nz - lp) * (1.0 - low)
        s = lp * e
        if tone is not None:
            ph += 2 * math.pi * tone / RATE
            s += math.sin(ph) * tone_amp * e
        out.append(s)
    return out


def _mix(*tracks):
    n = max(len(t) for t in tracks)
    out = [0.0] * n
    for tr in tracks:
        for i, s in enumerate(tr):
            out[i] += s
    return out


def _delay(track, sec):
    d = int(sec * RATE)
    return [0.0] * d + track


def _seq(parts):
    out = []
    for p in parts:
        out.extend(p)
    return out


def _square(ph):
    return 1.0 if math.sin(ph) >= 0 else -1.0


def _saw(ph):
    return 2.0 * ((ph / (2 * math.pi)) % 1.0) - 1.0


# ---------------- 组装 / UI ----------------
_save('install', _mix(
    _sweep(0.18, 520, 880, decay=2.0),
    _delay(_noise_burst(0.05, decay=8.0, low=0.2), 0.0),
))
_save('remove', _mix(
    _sweep(0.16, 760, 380, decay=2.5),
    _delay(_noise_burst(0.04, decay=9.0, low=0.25), 0.0),
))

# ---------------- 炮塔发射（不同武器不同音色） ----------------
_save('fire_basic', _sweep(0.12, 900, 300, decay=4.0, noise=0.18))
_save('fire_railgun', _mix(
    _sweep(0.22, 2400, 620, decay=3.5, noise=0.22, vibrato=0.15, vibrato_hz=70),
    _delay(_sweep(0.12, 1800, 420, decay=5.0, noise=0.15), 0.04),
))
_save('fire_cannon', _mix(
    _noise_burst(0.32, decay=5.0, low=0.9),
    _sweep(0.32, 120, 45, decay=2.5, noise=0.05),
))
_save('fire_shotgun', _mix(
    _noise_burst(0.20, decay=6.0, low=0.75),
    _sweep(0.20, 220, 90, decay=4.0, noise=0.02),
))
_save('fire_ricochet', _mix(
    _sweep(0.14, 1900, 1500, decay=3.0),
    _delay(_sweep(0.12, 2700, 2200, decay=4.5), 0.015),
    _delay(_noise_burst(0.03, decay=9.0, low=0.4), 0.0),
))
_save('fire_missile', _mix(
    _noise_burst(0.30, decay=3.0, low=0.55),
    _sweep(0.30, 320, 520, decay=2.5, noise=0.05),
))
_save('fire_laser', _mix(
    _sweep(0.40, 520, 540, decay=1.5, vibrato=0.08, vibrato_hz=26, noise=0.03),
    _sweep(0.40, 1040, 1060, decay=2.2, vibrato=0.06, vibrato_hz=18, noise=0.02),
    _delay(_noise_burst(0.12, decay=6.0, low=0.2), 0.0),
))
_save('fire_rapid', _sweep(0.05, 1200, 700, decay=6.0, noise=0.2))
_save('fire_close_in', _mix(
    _sweep(0.07, 1700, 1100, decay=6.0, noise=0.18),
    _delay(_noise_burst(0.02, decay=10.0, low=0.3), 0.0),
))
_save('fire_pentagon', _mix(
    _sweep(0.60, 110, 70, decay=1.5, noise=0.04),
    _sweep(0.60, 330, 660, decay=1.2, noise=0.02),
    _delay(_noise_burst(0.30, decay=3.0, low=0.6), 0.10),
))
_save('fire_killshot', _mix(
    _noise_burst(0.50, decay=4.0, low=0.9),
    _sweep(0.50, 150, 35, decay=2.0, noise=0.04),
    _delay(_sweep(0.30, 2600, 300, decay=4.0, noise=0.25), 0.0),
))
_save('fire_barrage', _seq([
    _mix(_noise_burst(0.11, decay=6.0, low=0.85), _sweep(0.11, 160, 80, decay=4.0)),
    _mix(_noise_burst(0.11, decay=6.0, low=0.85), _sweep(0.11, 150, 75, decay=4.0)),
    _mix(_noise_burst(0.13, decay=6.0, low=0.85), _sweep(0.13, 140, 70, decay=4.0)),
]))
_save('fire_nuke', _mix(
    _sweep(0.55, 90, 55, decay=1.2, noise=0.05),
    _noise_burst(0.55, decay=2.0, low=0.9),
    _sweep(0.55, 440, 220, decay=2.2, noise=0.02),
))
_save('fire_drone', _sweep(0.06, 820, 600, decay=6.0, noise=0.15))

# ---------------- 命中 / 爆炸 ----------------
_save('hit', _mix(
    _noise_burst(0.08, decay=8.0, low=0.5),
    _sweep(0.08, 190, 120, decay=6.0),
))
_save('explode_small', _mix(
    _noise_burst(0.25, decay=5.0, low=0.7),
    _sweep(0.25, 200, 55, decay=3.0, noise=0.05),
))
_save('explode_cannon', _mix(
    _noise_burst(0.42, decay=4.0, low=0.85),
    _sweep(0.42, 130, 35, decay=2.2, noise=0.04),
    _delay(_noise_burst(0.18, decay=5.0, low=0.5), 0.05),
))
_save('explode_big', _mix(
    _noise_burst(0.70, decay=3.0, low=0.9),
    _sweep(0.70, 110, 28, decay=1.8, noise=0.05),
    _delay(_noise_burst(0.35, decay=3.5, low=0.6), 0.12),
))
_save('explode_nuke', _mix(
    _noise_burst(1.20, decay=2.2, low=0.93),
    _sweep(1.20, 95, 22, decay=1.3, noise=0.04),
    _delay(_noise_burst(0.60, decay=2.8, low=0.7), 0.10),
    _delay(_sweep(0.50, 660, 120, decay=3.0, noise=0.2), 0.0),
))
_save('shield_block', _mix(
    _sweep(0.15, 1250, 900, decay=5.0),
    _delay(_noise_burst(0.04, decay=9.0, low=0.35), 0.0),
))
_save('shield_break', _mix(
    _sweep(0.35, 1500, 300, decay=2.5, noise=0.25, vibrato=0.2, vibrato_hz=55),
    _delay(_noise_burst(0.30, decay=4.0, low=0.4), 0.03),
))
_save('enemy_shield_break', _mix(
    _sweep(0.35, 1000, 220, decay=2.5, noise=0.25, vibrato=0.2, vibrato_hz=45),
    _delay(_noise_burst(0.30, decay=4.0, low=0.5), 0.03),
))

# ---------------- 模块音效 ----------------
_save('shield_on', _mix(
    _sweep(0.32, 480, 1400, decay=1.5, noise=0.03),
    _sweep(0.32, 240, 700, decay=1.8, noise=0.02),
))
_save('shield_charge', _sweep(0.12, 700, 950, decay=4.0, noise=0.05))
_save('shield_restore', _mix(
    _sweep(0.26, 600, 1200, decay=2.0, noise=0.02),
    _delay(_sweep(0.20, 900, 1500, decay=2.5), 0.05),
))
_save('curse_on', _mix(
    _sweep(0.70, 190, 85, decay=1.2, noise=0.06, vibrato=0.12, vibrato_hz=7),
    _sweep(0.70, 285, 128, decay=1.4, noise=0.04, vibrato=0.1, vibrato_hz=5),
    _delay(_sweep(0.50, 760, 240, decay=2.2, noise=0.08), 0.12),
))
_save('heal', _mix(
    _sweep(0.35, 523, 523, decay=1.6, noise=0.01),
    _delay(_sweep(0.30, 659, 659, decay=1.6), 0.06),
    _delay(_sweep(0.28, 784, 784, decay=1.6), 0.12),
))
_save('drone_deploy', _mix(
    _sweep(0.20, 600, 1300, decay=2.5, noise=0.03),
    _delay(_sweep(0.12, 1400, 1400, decay=4.0), 0.12),
))
_save('drone_rebuild', _mix(
    _sweep(0.18, 520, 1000, decay=2.5, noise=0.03),
    _delay(_sweep(0.10, 1100, 1100, decay=4.0), 0.10),
))

# ---------------- 敌人 ----------------
_save('enemy_fire', _mix(
    _sweep(0.12, 320, 150, decay=4.0, noise=0.12),
    _delay(_noise_burst(0.05, decay=8.0, low=0.6), 0.0),
))
_save('enemy_death', _mix(
    _noise_burst(0.40, decay=4.5, low=0.8),
    _sweep(0.40, 160, 45, decay=2.8, noise=0.05),
    _delay(_noise_burst(0.16, decay=6.0, low=0.5), 0.04),
))
_save('boss_attack', _mix(
    _sweep(0.50, 110, 60, decay=1.5, noise=0.05, vibrato=0.1, vibrato_hz=12),
    _sweep(0.50, 220, 420, decay=1.8, noise=0.04),
    _delay(_noise_burst(0.25, decay=3.5, low=0.7), 0.05),
))
_save('boss_death', _mix(
    _noise_burst(1.50, decay=1.8, low=0.92),
    _sweep(1.50, 100, 20, decay=1.0, noise=0.04),
    _delay(_noise_burst(0.80, decay=2.2, low=0.7), 0.15),
    _delay(_sweep(0.60, 500, 80, decay=2.5, noise=0.2), 0.05),
))
_save('healer_heal', _mix(
    _sweep(0.28, 660, 880, decay=2.0, noise=0.02),
    _delay(_sweep(0.22, 880, 990, decay=2.5), 0.06),
))

print('ALL SOUNDS DONE ->', OUT_DIR)

