import { useCallback, useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import type { TabId } from "./types";
import { Header } from "./components/Header";
import { Tabs } from "./components/Tabs";
import { OverviewTab } from "./components/OverviewTab";
import { ContractsTab } from "./components/ContractsTab";
import { EconomicsTab } from "./components/EconomicsTab";
import { ActionsTab } from "./components/ActionsTab";
import { InspectorTab } from "./components/InspectorTab";
import { ActivityTab } from "./components/ActivityTab";

function App() {
  const [tab, setTab] = useState<TabId>("overview");
  const queryClient = useQueryClient();

  const refresh = useCallback(() => {
    queryClient.invalidateQueries();
  }, [queryClient]);

  return (
    <>
      <div id="toast-container" aria-live="polite" />
      <Header onRefresh={refresh} />
      <main>
        <Tabs active={tab} onChange={setTab} />
        <div className="tab-panels">
          <section className="tab-panel active" role="tabpanel">
            {tab === "overview" && <OverviewTab />}
            {tab === "contracts" && <ContractsTab />}
            {tab === "economics" && <EconomicsTab />}
            {tab === "actions" && <ActionsTab />}
            {tab === "inspector" && <InspectorTab />}
            {tab === "activity" && <ActivityTab />}
          </section>
        </div>
      </main>
    </>
  );
}

export default App;
