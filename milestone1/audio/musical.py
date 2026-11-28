
import math

# =========================================================
# Configuration
# =========================================================
TABLE_SIZE = 1024
MAX_WAVE = 30000
MAX_ENV = 32767

# =========================================================
# Harmonic content for the waveform LUTs
# Each value represents the amplitude of a harmonic.
# Harmonic 1 = fundamental, 2 = 2x frequency, etc.
# =========================================================
piano_harmonics = [
    1.00, 0.65, 0.40, 0.25,
    0.16, 0.10, 0.06, 0.03
]

guitar_harmonics = [
    1.00, 0.50, 0.25, 0.12,
    0.08, 0.04, 0.02
]


# =========================================================
# Generate waveform LUT
# Output: signed 16-bit two's-complement hexadecimal
# =========================================================
def generate_waveform(harmonics, filename):

    samples = []

    for n in range(TABLE_SIZE):
        value = 0.0

        for k, amplitude in enumerate(harmonics, start=1):
            value += amplitude * math.sin(
                2.0 * math.pi * k * n / TABLE_SIZE
            )

        samples.append(value)

    # Normalize waveform peak
    peak = max(abs(x) for x in samples)

    with open(filename, "w") as f:
        for sample in samples:

            scaled = round(sample / peak * MAX_WAVE)

            # Signed 16-bit two's complement
            hex_value = scaled & 0xFFFF

            f.write(f"{hex_value:04X}\n")

    print(f"Generated {filename}")


# =========================================================
# Piano envelope
# Fast attack -> decay -> sustain
# =========================================================
def generate_piano_envelope(filename):

    with open(filename, "w") as f:

        for i in range(TABLE_SIZE):

            t = i / (TABLE_SIZE - 1)

            # Attack: 0 -> 100% in first 3% of note
            if t < 0.03:
                volume = t / 0.03

            # Decay: fall toward sustain level
            else:
                volume = 0.35 + 0.65 * math.exp(
                    -(t - 0.03) * 5.0
                )

            volume = max(0.0, min(1.0, volume))

            env_value = round(volume * MAX_ENV)

            f.write(f"{env_value:04X}\n")

    print(f"Generated {filename}")


# =========================================================
# Guitar envelope
# Sharp pluck -> continuous exponential decay
# =========================================================
def generate_guitar_envelope(filename):

    with open(filename, "w") as f:

        for i in range(TABLE_SIZE):

            t = i / (TABLE_SIZE - 1)

            # Plucked-string style decay
            volume = math.exp(-5.0 * t)

            volume = max(0.0, min(1.0, volume))

            env_value = round(volume * MAX_ENV)

            f.write(f"{env_value:04X}\n")

    print(f"Generated {filename}")


# =========================================================
# Generate all four LUTs
# =========================================================
generate_waveform(piano_harmonics, "piano1024.hex")
generate_waveform(guitar_harmonics, "guitar1024.hex")

generate_piano_envelope("piano_env.hex")
generate_guitar_envelope("guitar_env.hex")

print("All four LUT files generated successfully!")
