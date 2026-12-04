import { useEffect, useState } from "react";
import { decodeEventLog } from "viem";
import { useChainId, usePublicClient } from "wagmi";
import { abis } from "../abis";
import { manifestHasContracts } from "../config/manifests";
import { asAddr, useManifest } from "../hooks/useManifest";
import { explorerTx, formatEth, shortAddr } from "../lib/format";

export function ActivityTab() {
  const manifest = useManifest();
  const chainId = useChainId();
  const client = usePublicClient();
  const [items, setItems] = useState<{ text: string; tx?: string }[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    if (!client || !manifestHasContracts(manifest)) {
      setItems([{ text: "Manifest chưa có contract." }]);
      setLoading(false);
      return;
    }

    let cancelled = false;

    (async () => {
      setLoading(true);
      try {
        const controller = asAddr(manifest.contracts.ProtocolController);
        const current = await client.getBlockNumber();
        const from = current > 50_000n ? current - 50_000n : 0n;

        const logs = await client.getLogs({ address: controller, fromBlock: from, toBlock: current });

        const sorted = [...logs]
          .sort((a, b) => Number(b.blockNumber - a.blockNumber) || b.logIndex - a.logIndex)
          .slice(0, 12);

        const parsed = sorted
          .map((log) => {
            try {
              const ev = decodeEventLog({
                abi: abis.protocolController,
                data: log.data,
                topics: log.topics,
              });
              const args = ev.args as Record<string | number, unknown>;
              let detail = "";
              if (ev.eventName === "CreationFeeUpdated") {
                detail = `${formatEth(args[0] as bigint)} → ${formatEth(args[1] as bigint)}`;
              } else if (ev.eventName === "TradeFeeBpsUpdated") {
                detail = `${args[0]} → ${args[1]} bps`;
              } else if (ev.eventName === "GraduationThresholdUpdated") {
                detail = `${formatEth(args[0] as bigint)} → ${formatEth(args[1] as bigint)}`;
              } else if (ev.eventName === "ProtocolFeeRecipientUpdated") {
                detail = `${shortAddr(String(args[0]))} → ${shortAddr(String(args[1]))}`;
              } else if (ev.eventName === "ProtocolPaused" || ev.eventName === "ProtocolUnpaused") {
                detail = shortAddr(String(args[0]));
              } else {
                return null;
              }
              return {
                text: `${ev.eventName} — ${detail} · block ${log.blockNumber}`,
                tx: log.transactionHash,
              };
            } catch {
              return null;
            }
          })
          .filter(Boolean)
          .slice(0, 8) as { text: string; tx: string }[];

        if (!cancelled) {
          setItems(
            parsed.length ? parsed : [{ text: "Không có governance event trong 50k block gần nhất" }],
          );
        }
      } catch (e) {
        if (!cancelled) setItems([{ text: `Lỗi: ${(e as Error).message}` }]);
      } finally {
        if (!cancelled) setLoading(false);
      }
    })();

    return () => {
      cancelled = true;
    };
  }, [client, manifest, chainId]);

  if (loading) return <p className="loading">Đang tải...</p>;

  return (
    <ul id="activity-list">
      {items.map((item, i) => (
        <li key={i}>
          <strong>{item.text.split(" — ")[0]}</strong>
          {item.text.includes(" — ") ? ` — ${item.text.split(" — ").slice(1).join(" — ")}` : ""}
          {item.tx && (
            <>
              {" · "}
              <a href={explorerTx(chainId, item.tx)} target="_blank" rel="noopener">
                tx
              </a>
            </>
          )}
        </li>
      ))}
    </ul>
  );
}
