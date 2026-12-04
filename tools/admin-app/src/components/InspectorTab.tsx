import { useState } from "react";
import { isAddress, parseEther } from "viem";
import { usePublicClient } from "wagmi";
import { abis } from "../abis";
import { manifestHasContracts } from "../config/manifests";
import { asAddr, useManifest } from "../hooks/useManifest";
import { formatBps, formatEth, formatTokens } from "../lib/format";
import { AddrRow, KvRow } from "./AddrRow";

const CURVE_STATUS = ["Trading", "GraduationPending", "Migrated"];

interface InspectResult {
  token: string;
  curve: string;
  creator?: string;
  pool?: string;
  status?: number;
  tradeFeeBps?: bigint;
  graduationThreshold?: bigint;
  realEthReserve?: bigint;
  saleTokensRemaining?: bigint;
  quote?: [bigint, bigint];
  error?: string;
}

export function InspectorTab() {
  const manifest = useManifest();
  const client = usePublicClient();
  const hasContracts = manifestHasContracts(manifest);
  const factory = manifest.contracts.PumpFactoryV1;
  const [input, setInput] = useState("");
  const [result, setResult] = useState<InspectResult | null>(null);
  const [loading, setLoading] = useState(false);

  const inspect = async () => {
    if (!client || !isAddress(input)) return;
    setLoading(true);
    setResult(null);
    try {
      const addr = input as `0x${string}`;
      const isCurve = await client.readContract({
        address: asAddr(factory),
        abi: abis.pumpFactory,
        functionName: "isCurve",
        args: [addr],
      });

      let token: `0x${string}` = addr;
      let curve: `0x${string}` = addr;
      if (isCurve) {
        token = (await client.readContract({
          address: asAddr(factory),
          abi: abis.pumpFactory,
          functionName: "tokenByCurve",
          args: [addr],
        })) as `0x${string}`;
      } else {
        curve = (await client.readContract({
          address: asAddr(factory),
          abi: abis.pumpFactory,
          functionName: "getCurve",
          args: [addr],
        })) as `0x${string}`;
        if (curve === "0x0000000000000000000000000000000000000000") {
          setResult({ token: addr, curve: "", error: "Không tìm thấy curve cho token này." });
          return;
        }
      }

      const [state, creator, pool, tradeFeeBps, graduationThreshold, quote] = await Promise.all([
        client.readContract({ address: curve, abi: abis.bondingCurve, functionName: "getState" }),
        client.readContract({ address: curve, abi: abis.bondingCurve, functionName: "creator" }),
        client.readContract({ address: curve, abi: abis.bondingCurve, functionName: "pool" }),
        client.readContract({ address: curve, abi: abis.bondingCurve, functionName: "tradeFeeBps" }),
        client.readContract({ address: curve, abi: abis.bondingCurve, functionName: "graduationEthThreshold" }),
        client.readContract({
          address: curve,
          abi: abis.bondingCurve,
          functionName: "quoteBuyExactIn",
          args: [parseEther("0.01")],
        }).catch(() => undefined),
      ]);

      setResult({
        token,
        curve,
        creator: creator as string,
        pool: pool as string,
        status: Number((state as { status: number }).status),
        tradeFeeBps: tradeFeeBps as bigint,
        graduationThreshold: graduationThreshold as bigint,
        realEthReserve: (state as { realEthReserve: bigint }).realEthReserve,
        saleTokensRemaining: (state as { saleTokensRemaining: bigint }).saleTokensRemaining,
        quote: quote as [bigint, bigint] | undefined,
      });
    } catch (e) {
      setResult({ token: input, curve: "", error: (e as Error).message });
    } finally {
      setLoading(false);
    }
  };

  if (!hasContracts) return <p className="notice notice-warn">Chưa có factory trên network này.</p>;

  return (
    <>
      <div className="form-row inspector-form">
        <div className="form-group">
          <label htmlFor="inspect-input">Token hoặc curve address</label>
          <input
            id="inspect-input"
            type="text"
            value={input}
            onChange={(e) => setInput(e.target.value)}
            placeholder="0x..."
          />
        </div>
        <button type="button" className="btn btn-primary" onClick={inspect} disabled={loading}>
          {loading ? "Đang tra…" : "Tra cứu"}
        </button>
      </div>

      {result?.error && <p className="notice notice-warn">{result.error}</p>}

      {result && !result.error && result.curve && (
        <table className="kv-table">
          <tbody>
            <AddrRow label="Token" address={result.token} />
            <AddrRow label="Curve" address={result.curve} />
            <AddrRow label="Creator" address={result.creator} />
            <AddrRow label="Pool" address={result.pool} />
            <KvRow label="Status">
              <span>{CURVE_STATUS[result.status ?? 0] ?? "—"}</span>
            </KvRow>
            <KvRow label="Trade fee (snapshot)">{formatBps(result.tradeFeeBps)}</KvRow>
            <KvRow label="Graduation threshold (snapshot)">{formatEth(result.graduationThreshold)}</KvRow>
            <KvRow label="realEthReserve">{formatEth(result.realEthReserve)}</KvRow>
            <KvRow label="saleTokensRemaining">{formatTokens(result.saleTokensRemaining)}</KvRow>
            {result.quote && (
              <KvRow label="Quote buy 0.01 ETH">
                <span className="mono">
                  {formatTokens(result.quote[0])} tokens, fee {formatEth(result.quote[1])}
                </span>
              </KvRow>
            )}
          </tbody>
        </table>
      )}
    </>
  );
}
