#!/usr/bin/env bash
# Legacy build script — Vercel now uses tools/admin-app (see vercel.json).
set -euo pipefail
cd "$(dirname "$0")/../tools/admin-app"
npm ci
npm run build
echo "Built -> tools/admin-app/dist"
