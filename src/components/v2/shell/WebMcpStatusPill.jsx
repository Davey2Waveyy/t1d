import { WEBMCP_STATUS } from '../../../hooks/useWebMcpTools';

const LABELS = {
  [WEBMCP_STATUS.READY]: { text: 'WebMCP ready', tone: 'glucose-normal', icon: 'bolt' },
  [WEBMCP_STATUS.ERROR]: { text: 'WebMCP registration failed', tone: 'glucose-high', icon: 'error' },
};

export default function WebMcpStatusPill({ status }) {
  const label = LABELS[status];
  if (!label) return null;

  return (
    <div className="px-md pt-sm flex-shrink-0">
    <span
      className={`inline-flex items-center gap-1 self-start rounded-full border border-border-subtle bg-surface-overlay px-2 py-1 font-mono text-[10px] text-${label.tone}`}
      role="status"
    >
      <span className="material-symbols-outlined text-[13px]" aria-hidden="true">{label.icon}</span>
      {label.text}
    </span>
    </div>
  );
}
