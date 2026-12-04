import { useState } from "react";
import type { Connector } from "wagmi";
import {
  ProviderNotFoundError,
  useChainId,
  useConnect,
  useConnection,
  useDisconnect,
  useSwitchChain,
} from "wagmi";
import { chains, DEFAULT_CHAIN_ID } from "../config/chains";
import { useAvailableConnectors } from "../hooks/useAvailableConnectors";
import { useRoles } from "../hooks/useRoles";
import { showToast } from "../lib/toast";
import { WalletPickerModal } from "./WalletPickerModal";

function formatConnectError(error: Error) {
  if (error instanceof ProviderNotFoundError) {
    return "Không tìm thấy provider ví. Bật extension hoặc chọn ví khác.";
  }
  if ("shortMessage" in error && typeof error.shortMessage === "string") {
    return error.shortMessage;
  }
  return error.message || "Kết nối ví thất bại";
}

export function Header({ onRefresh }: { onRefresh: () => void }) {
  const chainId = useChainId();
  const { address, isConnected } = useConnection();
  const [pickerOpen, setPickerOpen] = useState(false);
  const { connectors: availableConnectors, scanning, hint, diag, rescan } =
    useAvailableConnectors(pickerOpen);
  const [connectingId, setConnectingId] = useState<string>();
  const { mutateAsync: connectAsync, isPending } = useConnect({
    mutation: {
      onSuccess() {
        showToast("Đã kết nối ví", "success");
        setPickerOpen(false);
      },
      onError(error: Error) {
        showToast(formatConnectError(error), "error");
      },
      onSettled() {
        setConnectingId(undefined);
      },
    },
  });
  const { disconnect } = useDisconnect();
  const { switchChain } = useSwitchChain();
  const roles = useRoles();

  const handleChainChange = (id: number) => {
    if (chainId !== id) switchChain({ chainId: id });
  };

  const handleWallet = () => {
    if (isConnected) {
      disconnect();
      showToast("Đã ngắt kết nối ví", "info");
      return;
    }
    setPickerOpen(true);
  };

  const handleSelectWallet = async (connector: Connector) => {
    setConnectingId(connector.uid);
    try {
      await connectAsync({ connector, chainId: chainId || DEFAULT_CHAIN_ID });
    } catch {
      // Toast handled in useConnect.onError
    }
  };

  return (
    <>
      <header>
        <div className="header-brand">
          <h1>SlideFun Admin</h1>
          <select
            aria-label="Chọn network"
            value={chainId || DEFAULT_CHAIN_ID}
            onChange={(e) => handleChainChange(Number(e.target.value))}
          >
            {chains.map((c) => (
              <option key={c.id} value={c.id}>
                {c.name} ({c.id})
              </option>
            ))}
          </select>
        </div>
        <div className="header-actions">
          <button type="button" className="btn" onClick={onRefresh}>
            Làm mới
          </button>
          <div className="wallet-info">
            {isConnected && address
              ? `${shortAddr(address)} · ${chains.find((c) => c.id === chainId)?.name}`
              : "Chưa kết nối ví"}
          </div>
          <div className="role-badges">
            {isConnected && roles.admin && <span className="badge badge-admin">Admin</span>}
            {isConnected && roles.dev && <span className="badge badge-dev">Dev</span>}
            {isConnected && roles.pauser && <span className="badge badge-pauser">Pauser</span>}
            {isConnected && roles.lockerAdmin && !roles.admin && (
              <span className="badge badge-admin">Locker Admin</span>
            )}
            {isConnected &&
              !roles.admin &&
              !roles.dev &&
              !roles.pauser &&
              !roles.lockerAdmin && <span className="badge badge-readonly">Read-only</span>}
          </div>
          <button type="button" className="btn btn-primary" onClick={handleWallet} disabled={isPending}>
            {isPending ? "Đang kết nối…" : isConnected ? "Ngắt kết nối" : "Kết nối ví"}
          </button>
        </div>
      </header>

      <WalletPickerModal
        open={pickerOpen}
        connectors={availableConnectors}
        scanning={scanning}
        hint={hint}
        diag={diag}
        connectingId={connectingId}
        onClose={() => {
          if (!connectingId) setPickerOpen(false);
        }}
        onSelect={handleSelectWallet}
        onRescan={rescan}
      />
    </>
  );
}

function shortAddr(addr: string) {
  return `${addr.slice(0, 6)}…${addr.slice(-4)}`;
}
