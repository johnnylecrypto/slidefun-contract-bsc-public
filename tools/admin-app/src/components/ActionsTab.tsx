import { useEffect, useState, type ReactNode } from "react";
import {
  useAccount,
  useReadContract,
  useWaitForTransactionReceipt,
  useWriteContract,
} from "wagmi";
import { isAddress, parseEther } from "viem";
import { abis } from "../abis";
import { manifestHasContracts } from "../config/manifests";
import { asAddr, useManifest } from "../hooks/useManifest";
import { useRoles } from "../hooks/useRoles";
import { ROLE_HASH } from "../lib/roles";

export function ActionsTab() {
  const manifest = useManifest();
  const roles = useRoles();
  const { isConnected } = useAccount();
  const hasContracts = manifestHasContracts(manifest);
  const controller = manifest.contracts.ProtocolController;
  const locker = manifest.contracts.PermanentLiquidityLocker;

  const { data: config } = useReadContract({
    address: asAddr(controller),
    abi: abis.protocolController,
    functionName: "getProtocolConfig",
    query: { enabled: hasContracts },
  });

  const { writeContract, data: txHash, isPending, error, reset } = useWriteContract();
  const { isLoading: isConfirming } = useWaitForTransactionReceipt({ hash: txHash });

  const [creationFee, setCreationFee] = useState("");
  const [tradeFee, setTradeFee] = useState("");
  const [graduation, setGraduation] = useState("");
  const [feeRecipient, setFeeRecipient] = useState("");
  const [poolFeePositionId, setPoolFeePositionId] = useState("");
  const [poolFeeRecipient, setPoolFeeRecipient] = useState("");
  const [grantDev, setGrantDev] = useState("");
  const [revokeDev, setRevokeDev] = useState("");
  const [grantPauser, setGrantPauser] = useState("");
  const [revokePauser, setRevokePauser] = useState("");

  useEffect(() => {
    if (!config) return;
    const [cf, tf, gt] = config as [bigint, bigint, bigint, boolean];
    setCreationFee((v) => v || (Number(cf) / 1e18).toString());
    setTradeFee((v) => v || tf.toString());
    setGraduation((v) => v || (Number(gt) / 1e18).toString());
  }, [config]);

  const busy = isPending || isConfirming;
  const canDev = roles.dev;
  const canPauser = roles.pauser;
  const canAdmin = roles.admin;
  const canLockerAdmin = roles.admin || roles.lockerAdmin;
  const poolFeePositionReady = /^\d+$/.test(poolFeePositionId.trim());

  const write = (label: string, params: Parameters<typeof writeContract>[0]) => {
    reset();
    writeContract(params);
    console.info(label, params);
  };

  return (
    <>
      <p className="form-hint">Nút bị disable nếu ví không có role tương ứng. {!isConnected && "Kết nối ví trước."}</p>
      {error && <p className="notice notice-warn">{error.message}</p>}
      {txHash && <p className="notice notice-info">Tx: {txHash}</p>}
      <div className="actions-grid">
        <ActionCard title="Creation fee (DEV)" disabled={!canDev || busy}>
          <input type="text" value={creationFee} onChange={(e) => setCreationFee(e.target.value)} placeholder="0.001" />
          <button
            type="button"
            className="btn btn-primary"
            disabled={!canDev || busy}
            onClick={() =>
              write("setCreationFee", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "setCreationFee",
                args: [parseEther(creationFee || "0")],
              })
            }
          >
            Cập nhật
          </button>
        </ActionCard>

        <ActionCard title="Trade fee bps (DEV)" disabled={!canDev || busy}>
          <input type="number" value={tradeFee} onChange={(e) => setTradeFee(e.target.value)} placeholder="100" />
          <button
            type="button"
            className="btn btn-primary"
            disabled={!canDev || busy}
            onClick={() =>
              write("setTradeFeeBps", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "setTradeFeeBps",
                args: [BigInt(tradeFee || "0")],
              })
            }
          >
            Cập nhật
          </button>
        </ActionCard>

        <ActionCard title="Graduation threshold (DEV)" disabled={!canDev || busy}>
          <input type="text" value={graduation} onChange={(e) => setGraduation(e.target.value)} placeholder="3" />
          <button
            type="button"
            className="btn btn-primary"
            disabled={!canDev || busy}
            onClick={() =>
              write("setGraduationEthThreshold", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "setGraduationEthThreshold",
                args: [parseEther(graduation || "0")],
              })
            }
          >
            Cập nhật
          </button>
        </ActionCard>

        <ActionCard title="Pause (PAUSER)" disabled={!canPauser || busy}>
          <button
            type="button"
            className="btn btn-danger"
            disabled={!canPauser || busy}
            onClick={() =>
              write("pause", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "pause",
              })
            }
          >
            Pause protocol
          </button>
        </ActionCard>

        <ActionCard title="Unpause (DEV)" disabled={!canDev || busy}>
          <button
            type="button"
            className="btn btn-primary"
            disabled={!canDev || busy}
            onClick={() =>
              write("unpause", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "unpause",
              })
            }
          >
            Unpause protocol
          </button>
        </ActionCard>

        <ActionCard title="Fee recipient (ADMIN)" disabled={!canAdmin || busy}>
          <input type="text" value={feeRecipient} onChange={(e) => setFeeRecipient(e.target.value)} placeholder="0x..." />
          <button
            type="button"
            className="btn btn-primary"
            disabled={!canAdmin || busy || !isAddress(feeRecipient)}
            onClick={() =>
              write("setProtocolFeeRecipient", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "setProtocolFeeRecipient",
                args: [feeRecipient as `0x${string}`],
              })
            }
          >
            Cập nhật
          </button>
        </ActionCard>

        <ActionCard title="Collect pool LP fees (LOCKER ADMIN)" disabled={!canLockerAdmin || busy}>
          <p className="form-hint">positionId từ event LiquidityMigrated. Chỉ claim trading fee; principal vẫn lock.</p>
          <input
            type="text"
            value={poolFeePositionId}
            onChange={(e) => setPoolFeePositionId(e.target.value)}
            placeholder="positionId (uint256)"
          />
          <input
            type="text"
            value={poolFeeRecipient}
            onChange={(e) => setPoolFeeRecipient(e.target.value)}
            placeholder="recipient 0x..."
          />
          <button
            type="button"
            className="btn btn-primary"
            disabled={!canLockerAdmin || busy || !poolFeePositionReady || !isAddress(poolFeeRecipient) || !locker}
            onClick={() =>
              write("collectFees", {
                address: asAddr(locker),
                abi: abis.permanentLiquidityLocker,
                functionName: "collectFees",
                args: [BigInt(poolFeePositionId.trim()), poolFeeRecipient as `0x${string}`],
              })
            }
          >
            Collect fees
          </button>
        </ActionCard>

        <ActionCard title="Grant DEV (ADMIN)" disabled={!canAdmin || busy}>
          <input type="text" value={grantDev} onChange={(e) => setGrantDev(e.target.value)} placeholder="0x..." />
          <button
            type="button"
            className="btn btn-primary"
            disabled={!canAdmin || busy || !isAddress(grantDev)}
            onClick={() =>
              write("grantDev", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "grantRole",
                args: [ROLE_HASH.DEV, grantDev as `0x${string}`],
              })
            }
          >
            Grant
          </button>
        </ActionCard>

        <ActionCard title="Revoke DEV (ADMIN)" disabled={!canAdmin || busy}>
          <input type="text" value={revokeDev} onChange={(e) => setRevokeDev(e.target.value)} placeholder="0x..." />
          <button
            type="button"
            className="btn btn-danger"
            disabled={!canAdmin || busy || !isAddress(revokeDev)}
            onClick={() =>
              write("revokeDev", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "revokeRole",
                args: [ROLE_HASH.DEV, revokeDev as `0x${string}`],
              })
            }
          >
            Revoke
          </button>
        </ActionCard>

        <ActionCard title="Grant PAUSER (ADMIN)" disabled={!canAdmin || busy}>
          <input type="text" value={grantPauser} onChange={(e) => setGrantPauser(e.target.value)} placeholder="0x..." />
          <button
            type="button"
            className="btn btn-primary"
            disabled={!canAdmin || busy || !isAddress(grantPauser)}
            onClick={() =>
              write("grantPauser", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "grantRole",
                args: [ROLE_HASH.PAUSER, grantPauser as `0x${string}`],
              })
            }
          >
            Grant
          </button>
        </ActionCard>

        <ActionCard title="Revoke PAUSER (ADMIN)" disabled={!canAdmin || busy}>
          <input type="text" value={revokePauser} onChange={(e) => setRevokePauser(e.target.value)} placeholder="0x..." />
          <button
            type="button"
            className="btn btn-danger"
            disabled={!canAdmin || busy || !isAddress(revokePauser)}
            onClick={() =>
              write("revokePauser", {
                address: asAddr(controller),
                abi: abis.protocolController,
                functionName: "revokeRole",
                args: [ROLE_HASH.PAUSER, revokePauser as `0x${string}`],
              })
            }
          >
            Revoke
          </button>
        </ActionCard>
      </div>
    </>
  );
}

function ActionCard({
  title,
  children,
  disabled,
}: {
  title: string;
  children: ReactNode;
  disabled?: boolean;
}) {
  return (
    <div className={`action-card${disabled ? " action-card-disabled" : ""}`}>
      <h4>{title}</h4>
      <div className="form-row">{children}</div>
    </div>
  );
}
