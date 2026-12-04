#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ABI_DIR="$ROOT/abi"
OUT="$ROOT/out"

mkdir -p "$ABI_DIR"

for contract in MemeTokenV1 PumpFactoryV1 BondingCurveV1 ProtocolController UniswapV3Migrator PermanentLiquidityLocker; do
  src="$OUT/$contract.sol/$contract.json"
  if [[ -f "$src" ]]; then
    cp "$src" "$ABI_DIR/$contract.json"
    echo "exported $contract"
  else
    echo "missing $src" >&2
    exit 1
  fi
done

rm -f "$ABI_DIR/FeeVault.json"

echo "ABI export complete -> $ABI_DIR"
