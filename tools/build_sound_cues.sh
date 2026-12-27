#!/usr/bin/env bash
# Build the six short sound cues and the looping music bed with ffmpeg.
# Run from the game folder:
#   bash tools/build_sound_cues.sh
# Writes assets/sounds/<moment>.wav, all mono 22.05 kHz 16-bit PCM: six cues
# under 1 second and music.wav about 40 seconds, quiet layered sine chords.
# No samples, music or third-party audio are used, so there is no copyright risk.
set -euo pipefail

cd "$(dirname "$0")/.."
FFMPEG="${FFMPEG:-ffmpeg}"
mkdir -p assets/sounds

# pack_take: quick rising blip (0.22 s).
"$FFMPEG" -hide_banner -loglevel error -y -f lavfi -i \
  "aevalsrc=0.35*sin(2*PI*(520+2300*t)*t)*exp(-9*t):s=22050:d=0.22" \
  -ac 1 -ar 22050 -c:a pcm_s16le assets/sounds/pack_take.wav

# guardian_wake: low rising growl plus a soft pink-noise breath (0.52 s).
"$FFMPEG" -hide_banner -loglevel error -y \
  -f lavfi -i "aevalsrc=0.32*sin(2*PI*(85+160*t)*t)*sin(PI*t/0.52)+0.07*sin(2*PI*60*t):s=22050:d=0.52" \
  -f lavfi -i "anoisesrc=d=0.52:c=pink:a=0.16:s=22050" \
  -filter_complex "[0:a][1:a]amix=inputs=2:normalize=0,afade=t=in:d=0.03,afade=t=out:st=0.44:d=0.08" \
  -ac 1 -ar 22050 -c:a pcm_s16le assets/sounds/guardian_wake.wav

# caught: falling tone plus a short white-noise hit (0.42 s).
"$FFMPEG" -hide_banner -loglevel error -y \
  -f lavfi -i "aevalsrc=0.4*sin(2*PI*(430-520*t)*t)*exp(-7*t):s=22050:d=0.42" \
  -f lavfi -i "anoisesrc=d=0.12:c=white:a=0.3:s=22050" \
  -filter_complex "[1:a]afade=t=out:st=0.02:d=0.1[noise];[0:a][noise]amix=inputs=2:normalize=0,afade=t=out:st=0.34:d=0.08" \
  -ac 1 -ar 22050 -c:a pcm_s16le assets/sounds/caught.wav

# deposit: two quick bell-like tones (0.38 s).
"$FFMPEG" -hide_banner -loglevel error -y -f lavfi -i \
  "aevalsrc=0.28*sin(2*PI*880*t)*exp(-18*t)+0.22*sin(2*PI*1320*t)*exp(-14*(t-0.11))*gt(t\,0.11):s=22050:d=0.38" \
  -ac 1 -ar 22050 -c:a pcm_s16le assets/sounds/deposit.wav

# rebirth: rising three-note arpeggio (0.82 s).
"$FFMPEG" -hide_banner -loglevel error -y -f lavfi -i \
  "aevalsrc=0.3*sin(2*PI*440*t)*exp(-5*t)+0.3*sin(2*PI*660*t)*exp(-5*(t-0.16))*gt(t\,0.16)+0.34*sin(2*PI*880*t)*exp(-4*(t-0.32))*gt(t\,0.32):s=22050:d=0.82" \
  -ac 1 -ar 22050 -c:a pcm_s16le assets/sounds/rebirth.wav

# upgrade: two rising bright chime tones (0.45 s).
"$FFMPEG" -hide_banner -loglevel error -y -f lavfi -i \
  "aevalsrc=0.3*sin(2*PI*660*t)*exp(-14*t)+0.28*sin(2*PI*990*t)*exp(-11*(t-0.12))*gt(t\,0.12):s=22050:d=0.45" \
  -ac 1 -ar 22050 -c:a pcm_s16le assets/sounds/upgrade.wav

# music: 40 s quiet bed. Five 8 s slow sine chords (A minor, F, C, G, A minor)
# layered at low volume, joined in order, with a soft fade in and fade out so
# the loop seam is gentle. Own synthesis only, no samples.
"$FFMPEG" -hide_banner -loglevel error -y \
  -f lavfi -i "aevalsrc=0.06*sin(2*PI*220*t)+0.045*sin(2*PI*261.63*t)+0.045*sin(2*PI*329.63*t)+0.02*sin(2*PI*110*t):s=22050:d=8" \
  -f lavfi -i "aevalsrc=0.06*sin(2*PI*174.61*t)+0.045*sin(2*PI*220*t)+0.045*sin(2*PI*261.63*t)+0.02*sin(2*PI*87.31*t):s=22050:d=8" \
  -f lavfi -i "aevalsrc=0.06*sin(2*PI*261.63*t)+0.045*sin(2*PI*329.63*t)+0.045*sin(2*PI*392*t)+0.02*sin(2*PI*130.81*t):s=22050:d=8" \
  -f lavfi -i "aevalsrc=0.06*sin(2*PI*196*t)+0.045*sin(2*PI*246.94*t)+0.045*sin(2*PI*293.66*t)+0.02*sin(2*PI*98*t):s=22050:d=8" \
  -f lavfi -i "aevalsrc=0.06*sin(2*PI*220*t)+0.045*sin(2*PI*261.63*t)+0.045*sin(2*PI*329.63*t)+0.02*sin(2*PI*110*t):s=22050:d=8" \
  -filter_complex "[0:a]afade=t=in:d=1.2,afade=t=out:st=6.8:d=1.2[c0];[1:a]afade=t=in:d=1.2,afade=t=out:st=6.8:d=1.2[c1];[2:a]afade=t=in:d=1.2,afade=t=out:st=6.8:d=1.2[c2];[3:a]afade=t=in:d=1.2,afade=t=out:st=6.8:d=1.2[c3];[4:a]afade=t=in:d=1.2,afade=t=out:st=6.8:d=1.2[c4];[c0][c1][c2][c3][c4]concat=n=5:v=0:a=1,afade=t=in:d=0.6,afade=t=out:st=39.0:d=1.0" \
  -ac 1 -ar 22050 -c:a pcm_s16le assets/sounds/music.wav

echo "wrote six cues and the music bed under assets/sounds"
