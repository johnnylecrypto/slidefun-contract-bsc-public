import { useManifest } from "../hooks/useManifest";
import { formatBps, formatEth, formatTokens } from "../lib/format";
import { KvRow } from "./AddrRow";

export function EconomicsTab() {
  const manifest = useManifest();
  const e = manifest.economics ?? {};

  const rows: [string, string][] = [
    ["Total supply", e.totalSupply ? `${formatTokens(BigInt(String(e.totalSupply)))} tokens` : "—"],
    ["Bonding curve amount", e.bondingCurveAmount ? formatTokens(BigInt(String(e.bondingCurveAmount))) : "—"],
    ["Liquidity allocation", e.liquidityAllocation ? formatTokens(BigInt(String(e.liquidityAllocation))) : "—"],
    ["toDexLiquidityBps", e.toDexLiquidityBps != null ? `${e.toDexLiquidityBps} (95%)` : "—"],
    ["tokenOffset", String(e.tokenOffset ?? "—")],
    ["ethOffset", e.ethOffset ? formatEth(BigInt(String(e.ethOffset))) : "—"],
    ["endMarketCapEth", e.endMarketCapEth ? formatEth(BigInt(String(e.endMarketCapEth))) : "—"],
    ["terminalSqrtPriceX96", String(e.terminalSqrtPriceX96 ?? "—")],
    ["Manifest creationFee", e.creationFee ? formatEth(BigInt(String(e.creationFee))) : "—"],
    ["Manifest tradeFeeBps", e.tradeFeeBps != null ? formatBps(Number(e.tradeFeeBps)) : "—"],
    [
      "Manifest graduationEthThreshold",
      e.graduationEthThreshold ? formatEth(BigInt(String(e.graduationEthThreshold))) : "—",
    ],
  ];

  return (
    <>
      <div className="notice notice-info">
        Các thông số cố định trong bytecode. Đổi <code>tradeFeeBps</code> / <code>graduationEthThreshold</code> trên
        controller chỉ áp dụng cho <strong>token mới</strong>.
      </div>
      <table className="kv-table">
        <tbody>
          {rows.map(([label, value]) => (
            <KvRow key={label} label={label}>
              <span className="mono">{value}</span>
            </KvRow>
          ))}
        </tbody>
      </table>
    </>
  );
}
