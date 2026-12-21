#!/bin/bash
# Atajo 1 — Recibe el video maestro como argumento.
# Pide composicion.txt con un popup, corta cada fragmento y une los trailers.
# En la acción de Atajos: Shell = /bin/bash, "Pasar entrada" = como argumentos.
# La última línea de salida es la carpeta creada, para encadenar la marca.
set -euo pipefail
export LC_ALL=C

FFMPEG=""
FFPROBE=""
for dir in /opt/homebrew/bin /usr/local/bin /opt/local/bin; do
  if [ -z "$FFMPEG" ] && [ -x "$dir/ffmpeg" ]; then FFMPEG="$dir/ffmpeg"; fi
  if [ -z "$FFPROBE" ] && [ -x "$dir/ffprobe" ]; then FFPROBE="$dir/ffprobe"; fi
done
if [ -z "$FFMPEG" ]; then FFMPEG=$(command -v ffmpeg || true); fi
if [ -z "$FFPROBE" ]; then FFPROBE=$(command -v ffprobe || true); fi
if [ -z "$FFMPEG" ] || [ -z "$FFPROBE" ]; then
  echo "No encuentro ffmpeg. En Terminal: brew install ffmpeg" >&2
  exit 1
fi

decode_path() {
  local value="$1"
  case "$value" in
    file://*)
      python3 -c 'import sys, urllib.parse; print(urllib.parse.unquote(sys.argv[1][7:]))' "$value"
      ;;
    *)
      printf '%s\n' "$value"
      ;;
  esac
}

MASTER=$(decode_path "${1:-}")
if [ ! -f "$MASTER" ]; then
  if ! MASTER=$(/usr/bin/osascript <<'APPLESCRIPT'
POSIX path of (choose file with prompt "Elegí el video maestro:" of type {"public.movie", "public.mpeg-4", "com.apple.quicktime-movie"})
APPLESCRIPT
  ); then
    exit 0
  fi
fi
MASTER=${MASTER%$'\r'}

if ! MANIFEST=$(/usr/bin/osascript <<'APPLESCRIPT'
POSIX path of (choose file with prompt "Elegí el manifiesto composicion.txt:" of type {"public.plain-text", "public.text"})
APPLESCRIPT
); then
  exit 0
fi
MANIFEST=${MANIFEST%$'\r'}
if [ ! -f "$MANIFEST" ]; then
  echo "No encuentro el manifiesto: $MANIFEST" >&2
  exit 1
fi

CLIP_S=""
CUR_INDEX=""
CUR_LETTER=""
CUR_STARTS=""
TRAILER_COUNT=0

PARENT=$(cd "$(dirname "$MASTER")" && pwd -P)
STAMP=$(date +%Y%m%d_%H%M%S)
OUT="$PARENT/Trailers_$STAMP"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/corte_trailers.XXXXXXXX")
mkdir -p "$OUT"
trap 'rm -rf "$TMP"' EXIT

TRANSFER=$("$FFPROBE" -v error -select_streams v:0 -show_entries stream=color_transfer -of default=nw=1:nk=1 "$MASTER" | head -1 || true)
case "$TRANSFER" in
  arib-std-b67|*hlg*|*HLG*)
    VF="zscale=pin=bt2020:tin=arib-std-b67:min=bt2020nc:t=linear:npl=100,format=gbrpf32le,tonemap=hable:desat=0,zscale=p=bt709:t=bt709:m=bt709:r=tv,scale=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p"
    echo "El maestro es HLG. Lo paso a Rec.709 para que no quede saturado." >&2
    ;;
  smpte2084|*2084*|*pq*|*PQ*)
    VF="zscale=pin=bt2020:tin=smpte2084:min=bt2020nc:t=linear:npl=100,format=gbrpf32le,tonemap=hable:desat=0,zscale=p=bt709:t=bt709:m=bt709:r=tv,scale=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p"
    echo "El maestro es PQ. Lo paso a Rec.709 para que no quede saturado." >&2
    ;;
  *)
    VF="scale=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p"
    ;;
esac

flush_trailer() {
  if [ -z "$CUR_INDEX" ] || [ ! -s "$CUR_STARTS" ]; then
    CUR_INDEX=""
    CUR_LETTER=""
    CUR_STARTS=""
    return 0
  fi

  if [ -z "$CLIP_S" ]; then
    echo "Apareció un trailer antes de la línea clip_s." >&2
    exit 1
  fi
  local label list n=0 start dest
  printf -v label 'trailer-%02d-%s' "$((10#$CUR_INDEX))" "$CUR_LETTER"
  list="$TMP/concat.txt"
  : > "$list"
  echo "Uniendo $label..." >&2

  while IFS= read -r start; do
    [ -n "$start" ] || continue
    n=$((n + 1))
    dest="$TMP/${label}_${n}.mp4"
    "$FFMPEG" -y -nostdin -hide_banner -loglevel error \
      -ss "$start" -t "$CLIP_S" -i "$MASTER" \
      -map 0:v:0 -map '0:a:0?' \
      -vf "$VF" \
      -c:v libx264 -preset veryfast -crf 18 -pix_fmt yuv420p \
      -c:a aac -b:a 192k \
      "$dest"
    printf "file '%s'\n" "$dest" >> "$list"
  done < "$CUR_STARTS"

  "$FFMPEG" -y -nostdin -hide_banner -loglevel error \
    -f concat -safe 0 -i "$list" \
    -map 0:v:0 -map '0:a:0?' \
    -c copy -movflags +faststart \
    "$OUT/$label.mp4"

  TRAILER_COUNT=$((TRAILER_COUNT + 1))
  echo "Listo: $label.mp4" >&2
  CUR_INDEX=""
  CUR_LETTER=""
  CUR_STARTS=""
}

while IFS= read -r line || [ -n "$line" ]; do
  line=${line%$'\r'}
  if [[ "$line" =~ ^clip_s:[[:space:]]*([0-9]+([.][0-9]+)?) ]]; then
    CLIP_S="${BASH_REMATCH[1]}"
    continue
  fi
  if [[ "$line" =~ ^TRAILER[[:space:]]+([0-9]+)[[:space:]]+base[[:space:]]+([A-Za-z]+) ]]; then
    flush_trailer
    CUR_INDEX="${BASH_REMATCH[1]}"
    CUR_LETTER="${BASH_REMATCH[2]}"
    CUR_STARTS="$TMP/starts_${CUR_INDEX}_${CUR_LETTER}.txt"
    : > "$CUR_STARTS"
    continue
  fi
  if [ "$line" = "USOS" ] || [ "$line" = "NOTAS" ]; then
    flush_trailer
    continue
  fi
  if [ -n "$CUR_INDEX" ] && [[ "$line" =~ ^[0-9]+[[:space:]]+[0-9][0-9][[:space:]]+[^[:space:]]+[[:space:]]+([0-9]+[.][0-9]+)[[:space:]] ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}" >> "$CUR_STARTS"
  fi
done < "$MANIFEST"
flush_trailer

if [ -z "$CLIP_S" ]; then
  echo "El manifiesto no tiene la línea clip_s." >&2
  exit 1
fi
if [ "$TRAILER_COUNT" -lt 1 ]; then
  echo "No encontré trailers en el manifiesto. Tiene que decir TRAILER 1 base A y las líneas de cada clip." >&2
  exit 1
fi

cp "$MANIFEST" "$OUT/composicion.txt"
/usr/bin/open "$OUT"
echo "Trailers exportados: $TRAILER_COUNT" >&2
printf '%s\n' "$OUT"
