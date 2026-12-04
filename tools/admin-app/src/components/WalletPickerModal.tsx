import type { Connector } from "wagmi";
import type { WalletDiag } from "../hooks/useAvailableConnectors";

type WalletPickerModalProps = {
  open: boolean;
  connectors: readonly Connector[];
  scanning?: boolean;
  hint?: string;
  diag?: WalletDiag;
  connectingId?: string;
  onClose: () => void;
  onSelect: (connector: Connector) => void;
  onRescan: () => void;
};

export function WalletPickerModal({
  open,
  connectors,
  scanning = false,
  hint,
  diag,
  connectingId,
  onClose,
  onSelect,
  onRescan,
}: WalletPickerModalProps) {
  if (!open) return null;

  return (
    <div className="wallet-modal-backdrop" onClick={onClose} role="presentation">
      <div
        className="wallet-modal"
        role="dialog"
        aria-modal="true"
        aria-labelledby="wallet-modal-title"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="wallet-modal-header">
          <h2 id="wallet-modal-title">Chọn ví</h2>
          <div className="wallet-modal-actions">
            <button type="button" className="btn btn-icon" onClick={onRescan} disabled={scanning}>
              Quét lại
            </button>
            <button type="button" className="btn btn-icon wallet-modal-close" onClick={onClose} aria-label="Đóng">
              ✕
            </button>
          </div>
        </div>

        {scanning ? (
          <p className="wallet-modal-empty">Đang quét ví đã cài…</p>
        ) : connectors.length === 0 ? (
          <div className="wallet-modal-empty">
            <p className="wallet-modal-hint">{hint}</p>
            {diag && (
              <pre className="wallet-diag">
                {`ethereum: ${diag.hasEthereum}
phantom: ${diag.hasPhantomEthereum}
localhost: ${diag.isLocalhost}
url: ${diag.href}`}
              </pre>
            )}
          </div>
        ) : (
          <ul className="wallet-list">
            {connectors.map((connector) => (
              <li key={connector.uid}>
                <button
                  type="button"
                  className="wallet-option"
                  disabled={Boolean(connectingId)}
                  onClick={() => onSelect(connector)}
                >
                  <WalletIcon connector={connector} />
                  <span className="wallet-option-name">
                    {connectingId === connector.uid ? `Đang kết nối ${connector.name}…` : connector.name}
                  </span>
                </button>
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}

function WalletIcon({ connector }: { connector: Connector }) {
  const icon = connector.icon;
  if (typeof icon === "string" && icon.length > 0) {
    return <img className="wallet-option-icon" src={icon} alt="" />;
  }
  return <span className="wallet-option-icon wallet-option-icon-fallback">{connector.name.slice(0, 1)}</span>;
}
