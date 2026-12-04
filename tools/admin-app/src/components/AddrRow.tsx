import type { ReactNode } from "react";
import { explorerAddress, shortAddr } from "../lib/format";
import { useChainId } from "wagmi";

interface AddrRowProps {
  label: string;
  address?: string;
}

export function AddrRow({ label, address }: AddrRowProps) {
  const chainId = useChainId();

  if (!address || address === "0x0000000000000000000000000000000000000000") {
    return (
      <tr>
        <th>{label}</th>
        <td className="mono muted">—</td>
      </tr>
    );
  }

  const copy = async () => {
    await navigator.clipboard.writeText(address);
  };

  return (
    <tr>
      <th>{label}</th>
      <td>
        <div className="addr-block">
          <code className="addr-value" title={address}>
            {shortAddr(address)}
          </code>
          <div className="addr-actions">
            <a href={explorerAddress(chainId, address)} target="_blank" rel="noopener" className="btn btn-icon">
              Explorer
            </a>
            <button type="button" className="btn btn-icon" onClick={copy}>
              Copy
            </button>
          </div>
        </div>
      </td>
    </tr>
  );
}

export function KvRow({ label, children }: { label: string; children: ReactNode }) {
  return (
    <tr>
      <th>{label}</th>
      <td>{children}</td>
    </tr>
  );
}
