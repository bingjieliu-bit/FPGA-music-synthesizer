import math

# ============================================================
# SETTINGS
# ============================================================
TABLE_SIZE = 512
MAX_AMPLITUDE = 30000

# ============================================================
# HARMONIC CONTENT
# Each entry represents the relative strength of a harmonic.
# harmonic 1 = fundamental
# harmonic 2 = 2x frequency
# harmonic 3 = 3x frequency, etc.
# ============================================================

PIANO_HARMONICS = [
    1.00,   # Fundamental
    0.65,   # 2nd harmonic
    0.40,   # 3rd harmonic
    0.25,   # 4th harmonic
    0.16,   # 5th harmonic
    0.10,   # 6th harmonic
    0.06,   # 7th harmonic
    0.04,   # 8th harmonic
]

GUITAR_HARMONICS = [
    1.00,   # Fundamental
    0.50,   # 2nd harmonic
    0.25,   # 3rd harmonic
    0.12,   # 4th harmonic
    0.08,   # 5th harmonic
    0.04,   # 6th harmonic
    0.02,   # 7th harmonic
]


# ============================================================
# GENERATE WAVEFORM
# ============================================================
def generate_waveform(harmonics, table_size=TABLE_SIZE):
    waveform = []

    for i in range(table_size):
        phase = 2.0 * math.pi * i / table_size
        sample = 0.0

        # Add all harmonics together
        for harmonic_num, amplitude in enumerate(harmonics, start=1):
            sample += amplitude * math.sin(harmonic_num * phase)

        waveform.append(sample)

    # Normalize waveform to use full ROM amplitude range
    peak = max(abs(x) for x in waveform)

    if peak == 0:
        return [0] * table_size

    normalized = [
        int((sample / peak) * MAX_AMPLITUDE)
        for sample in waveform
    ]

    return normalized


# ============================================================
# WRITE SIGNED 16-BIT HEX FILE
# ============================================================
def write_hex(filename, waveform):
    with open(filename, "w") as f:
        for sample in waveform:

            # Convert signed number into 16-bit two's complement
            hex_value = sample & 0xFFFF

            f.write(f"{hex_value:04X}\n")

    print(f"Generated {filename} ({len(waveform)} samples)")


# ============================================================
# MAIN
# ============================================================
def main():

    # Generate piano waveform
    piano_wave = generate_waveform(PIANO_HARMONICS)
    write_hex("piano512.hex", piano_wave)

    # Generate guitar waveform
    guitar_wave = generate_waveform(GUITAR_HARMONICS)
    write_hex("guitar512.hex", guitar_wave)

    print("Done!")


if __name__ == "__main__":
    main()