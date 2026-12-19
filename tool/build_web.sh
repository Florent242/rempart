#!/usr/bin/env bash
# Construit la version web de Rempart avec la configuration Supabase du projet.
#
# Variables surchargeables :
#   SUPABASE_URL, SUPABASE_ANON_KEY, BASE_HREF, OUT
# Exemple GitHub Pages sous /rempart/ :
#   BASE_HREF=/rempart/ ./tool/build_web.sh
set -euo pipefail
cd "$(dirname "$0")/.."

SUPABASE_URL="${SUPABASE_URL:-https://uvxxostooucxgmlvcoge.supabase.co}"
SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-sb_publishable_4_o4txNXQjr7G22ETB729A_vun0G8LB}"
BASE_HREF="${BASE_HREF:-/}"
OUT="${OUT:-build/web}"

flutter build web --release \
  --base-href "$BASE_HREF" \
  --no-web-resources-cdn \
  --pwa-strategy=none \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY" \
  -o "$OUT"

# Élagage : build dart2js + CanvasKit local uniquement (pas de skwasm/wimp ni
# de fichiers de symboles). Le navigateur ne télécharge que canvaskit(.js/.wasm).
rm -f "$OUT"/canvaskit/*.symbols "$OUT"/canvaskit/skwasm* "$OUT"/canvaskit/wimp*
rm -f "$OUT"/flutter_service_worker.js

echo
echo "Build web prêt : $OUT"
echo "Aperçu local : python3 -m http.server 8080 --directory $OUT"
echo "Puis http://localhost:8080"
