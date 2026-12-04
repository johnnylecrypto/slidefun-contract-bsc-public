import { useReadContracts } from "wagmi";
import { abis } from "../abis";
import { manifestHasContracts } from "../config/manifests";
import { asAddr, useManifest } from "../hooks/useManifest";
import { AddrRow, KvRow } from "./AddrRow";

export function ContractsTab() {
  const manifest = useManifest();
  const hasContracts = manifestHasContracts(manifest);
  const c = manifest.contracts;
  const uni = manifest.uniswap ?? {};

  const { data } = useReadContracts({
    contracts: hasContracts
      ? [
          { address: asAddr(c.PumpFactoryV1), abi: abis.pumpFactory, functionName: "tokenCount" },
          { address: asAddr(c.PumpFactoryV1), abi: abis.pumpFactory, functionName: "controller" },
          { address: asAddr(c.PumpFactoryV1), abi: abis.pumpFactory, functionName: "migrator" },
          { address: asAddr(c.UniswapV3Migrator), abi: abis.uniswapMigrator, functionName: "factory" },
          { address: asAddr(c.UniswapV3Migrator), abi: abis.uniswapMigrator, functionName: "controller" },
          { address: asAddr(c.UniswapV3Migrator), abi: abis.uniswapMigrator, functionName: "poolFee" },
          { address: asAddr(c.UniswapV3Migrator), abi: abis.uniswapMigrator, functionName: "positionManager" },
          { address: asAddr(c.UniswapV3Migrator), abi: abis.uniswapMigrator, functionName: "v3Factory" },
          { address: asAddr(c.UniswapV3Migrator), abi: abis.uniswapMigrator, functionName: "weth" },
          { address: asAddr(c.UniswapV3Migrator), abi: abis.uniswapMigrator, functionName: "locker" },
          {
            address: asAddr(c.ProtocolController),
            abi: abis.protocolController,
            functionName: "protocolFeeRecipient",
          },
        ]
      : [],
    query: { enabled: hasContracts },
  });

  if (!hasContracts) {
    return <p className="notice notice-warn">Manifest chưa có địa chỉ contract.</p>;
  }

  const poolFee = data?.[5]?.result as number | undefined;

  return (
    <>
      <div className="panel-grid panel-grid-2">
        <div className="panel-card">
          <h3>Core protocol</h3>
          <table className="kv-table kv-table-addr">
            <tbody>
              <AddrRow label="ProtocolController" address={c.ProtocolController} />
              <AddrRow label="PumpFactoryV1" address={c.PumpFactoryV1} />
              <AddrRow label="UniswapV3Migrator" address={c.UniswapV3Migrator} />
              <AddrRow label="PermanentLiquidityLocker" address={c.PermanentLiquidityLocker} />
              <AddrRow label="Fee address" address={data?.[10]?.result as string} />
              <KvRow label="Token count">{String(data?.[0]?.result ?? "—")}</KvRow>
            </tbody>
          </table>
        </div>
        <div className="panel-card">
          <h3>Factory &amp; Migrator</h3>
          <table className="kv-table kv-table-addr">
            <tbody>
              <AddrRow label="Factory → controller" address={data?.[1]?.result as string} />
              <AddrRow label="Factory → migrator" address={data?.[2]?.result as string} />
              <AddrRow label="Migrator → factory" address={data?.[3]?.result as string} />
              <AddrRow label="Migrator → controller" address={data?.[4]?.result as string} />
              <KvRow label="Pool fee tier">
                {poolFee != null ? `${poolFee} (${poolFee / 10000}%)` : "—"}
              </KvRow>
              <AddrRow label="Position manager" address={data?.[6]?.result as string} />
              <AddrRow label="V3 factory" address={data?.[7]?.result as string} />
              <AddrRow label="WETH" address={data?.[8]?.result as string} />
              <AddrRow label="Locker" address={data?.[9]?.result as string} />
            </tbody>
          </table>
        </div>
      </div>
      <div className="panel-card panel-card-full">
        <h3>Uniswap (external)</h3>
        <table className="kv-table kv-table-addr">
          <tbody>
            <AddrRow label="v3Factory (manifest)" address={uni.v3Factory} />
            <AddrRow label="positionManager (manifest)" address={uni.positionManager} />
            <AddrRow label="weth (manifest)" address={uni.weth} />
            <AddrRow label="swapRouter (manifest)" address={uni.swapRouter} />
          </tbody>
        </table>
      </div>
    </>
  );
}
