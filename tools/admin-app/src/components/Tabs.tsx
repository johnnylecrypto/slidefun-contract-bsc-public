import type { TabId } from "../types";

const TABS: { id: TabId; label: string }[] = [
  { id: "overview", label: "Tổng quan" },
  { id: "contracts", label: "Contracts" },
  { id: "economics", label: "Economics" },
  { id: "actions", label: "Quản trị" },
  { id: "inspector", label: "Tra cứu" },
  { id: "activity", label: "Hoạt động" },
];

interface TabsProps {
  active: TabId;
  onChange: (tab: TabId) => void;
}

export function Tabs({ active, onChange }: TabsProps) {
  return (
    <nav className="tab-nav" role="tablist" aria-label="Admin sections">
      {TABS.map((tab) => (
        <button
          key={tab.id}
          type="button"
          role="tab"
          aria-selected={active === tab.id}
          className={`tab-btn${active === tab.id ? " active" : ""}`}
          onClick={() => onChange(tab.id)}
        >
          {tab.label}
        </button>
      ))}
    </nav>
  );
}
