#!/bin/bash
# Atajo 2 — Acción separada. Recibe la carpeta que imprimió el script anterior,
# o abre un selector si no le llega ninguna. Pide el PNG con un popup.
# En la acción de Atajos: Shell = /bin/bash, "Pasar entrada" = como argumentos.
set -euo pipefail
export LC_ALL=C

ANCHO_MARCA=0.50
MARGEN_IZQUIERDO=0.05
MARGEN_INFERIOR=0.05
OPACIDAD=0.55

FFMPEG=""
for dir in /opt/homebrew/bin /usr/local/bin /opt/local/bin; do
  if [ -x "$dir/ffmpeg" ]; then FFMPEG="$dir/ffmpeg"; break; fi
done
if [ -z "$FFMPEG" ]; then FFMPEG=$(command -v ffmpeg || true); fi
if [ -z "$FFMPEG" ]; then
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

DIR=$(decode_path "${1:-}")
DIR=${DIR%$'\r'}
if [ ! -d "$DIR" ]; then
  if ! DIR=$(/usr/bin/osascript <<'APPLESCRIPT'
POSIX path of (choose folder with prompt "Elegí la carpeta con los trailers ya unidos:")
APPLESCRIPT
  ); then
    exit 0
  fi
fi
DIR=${DIR%/}

if ! MARCA=$(/usr/bin/osascript <<'APPLESCRIPT'
POSIX path of (choose file with prompt "Elegí la marca de agua PNG:" of type {"public.png"})
APPLESCRIPT
); then
  exit 0
fi
MARCA=${MARCA%$'\r'}
case "$MARCA" in
  *.png|*.PNG) ;;
  *)
    echo "La marca tiene que ser un PNG: $MARCA" >&2
    exit 1
    ;;
esac

DESTINO="$DIR/con-marca"
mkdir -p "$DESTINO"

FILTRO="[0:V:0]split[base][ref];\
[1:v:0][ref]scale=w='max(1,round(rw*${ANCHO_MARCA}))':h=-1,format=rgba,\
colorchannelmixer=aa=${OPACIDAD}[logo];\
[base][logo]overlay=x='round(main_w*${MARGEN_IZQUIERDO})':\
y='main_h-overlay_h-round(main_h*${MARGEN_INFERIOR})':\
format=yuv444:alpha=straight:eof_action=repeat:repeatlast=1,\
pad=w='ceil(iw/2)*2':h='ceil(ih/2)*2':x=0:y=0,format=yuv420p[v]"

CREADOS=0
shopt -s nullglob
for clip in "$DIR"/*.mp4 "$DIR"/*.mov "$DIR"/*.m4v "$DIR"/*.MP4 "$DIR"/*.MOV; do
  nombre=$(basename "$clip")
  base="${nombre%.*}"
  case "$base" in
    *_WTMK|*_wtmk) continue ;;
  esac
  salida="$DESTINO/${base}_WTMK.mp4"
  if [ -e "$salida" ]; then
    echo "Omitido (ya existe): ${base}_WTMK.mp4" >&2
    continue
  fi
  echo "Marcando $nombre..." >&2
  "$FFMPEG" -y -nostdin -hide_banner -loglevel error \
    -i "$clip" -i "$MARCA" \
    -filter_complex "$FILTRO" \
    -map '[v]' -map '0:a?' \
    -c:v libx264 -preset fast -crf 18 \
    -c:a aac -b:a 192k \
    -movflags +faststart \
    "$salida"
  CREADOS=$((CREADOS + 1))
done
shopt -u nullglob

if [ "$CREADOS" -eq 0 ]; then
  echo "No marqué ningún trailer en $DIR" >&2
  exit 1
fi

/usr/bin/open "$DESTINO"
echo "Marcados: $CREADOS" >&2
printf '%s\n' "$DESTINO"
