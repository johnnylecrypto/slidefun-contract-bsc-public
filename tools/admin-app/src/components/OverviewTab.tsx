import { useReadContract, useBalance } from "wagmi";
import { abis } from "../abis";
import { manifestHasContracts } from "../config/manifests";
import { asAddr, useManifest } from "../hooks/useManifest";
import { formatBps, formatEth } from "../lib/format";
import { AddrRow, KvRow } from "./AddrRow";

export function OverviewTab() {
  const manifest = useManifest();
  const hasContracts = manifestHasContracts(manifest);
  const controller = manifest.contracts.ProtocolController;

  const { data: config } = useReadContract({
    address: asAddr(controller),
    abi: abis.protocolController,
    functionName: "getProtocolConfig",
    query: { enabled: hasContracts },
  });

  const { data: recipient } = useReadContract({
    address: asAddr(controller),
    abi: abis.protocolController,
    functionName: "protocolFeeRecipient",
    query: { enabled: hasContracts },
  });

  const feeRecipient = typeof recipient === "string" ? recipient : undefined;
  const { data: balance } = useBalance({
    address: feeRecipient ? asAddr(feeRecipient) : undefined,
    query: { enabled: hasContracts && Boolean(feeRecipient) },
  });

  if (!hasContracts) {
    return <p className="notice notice-warn">Manifest chưa có địa chỉ contract trên network này.</p>;
  }

  type ProtocolConfig = readonly [bigint, bigint, bigint, boolean];
  const cfg = config as ProtocolConfig | undefined;
  const creationFee = cfg?.[0];
  const tradeFeeBps = cfg?.[1];
  const graduationThreshold = cfg?.[2];
  const paused = cfg?.[3];

  return (
    <div className="panel-grid panel-grid-2">
      <div className="panel-card">
        <h3>
          Config on-chain{" "}
          {paused ? (
            <span className="badge badge-paused">PAUSED</span>
          ) : (
            <span className="badge badge-active">ACTIVE</span>
          )}
        </h3>
        <table className="kv-table">
          <tbody>
            <KvRow label="Creation fee">
              <span className="mono">{formatEth(creationFee)}</span>
            </KvRow>
            <KvRow label="Trade fee">{formatBps(Number(tradeFeeBps ?? 0))}</KvRow>
            <KvRow label="Graduation threshold">
              <span className="mono">{formatEth(graduationThreshold)}</span>
            </KvRow>
            <KvRow label="Paused">{paused ? "Có" : "Không"}</KvRow>
          </tbody>
        </table>
      </div>
      <div className="panel-card">
        <h3>Fee address</h3>
        <table className="kv-table">
          <tbody>
            <AddrRow label="Protocol fee recipient" address={feeRecipient} />
            <KvRow label="ETH balance">
              <span className="mono">{balance ? formatEth(balance.value) : "—"}</span>
            </KvRow>
            <KvRow label="Mode">Direct push (no FeeVault / claim)</KvRow>
          </tbody>
        </table>
      </div>
    </div>
  );
}
