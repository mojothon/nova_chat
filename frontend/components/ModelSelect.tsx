interface ModelSelectProps {
  models: string[];
  value: string;
  onChange: (model: string) => void;
  disabled?: boolean;
}

/** Dropdown for choosing the chat model served by the Nova backend. */
export default function ModelSelect({
  models,
  value,
  onChange,
  disabled,
}: ModelSelectProps) {
  return (
    <label className="flex min-w-0 items-center gap-2 text-xs text-slate-500">
      <svg
        className="hidden shrink-0 sm:block"
        width="14"
        height="14"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth="2"
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
      >
        <rect x="3" y="3" width="18" height="18" rx="2" />
        <path d="M3 9h18" />
        <path d="M9 21V9" />
      </svg>
      <select
        value={value}
        onChange={(e) => onChange(e.target.value)}
        disabled={disabled || models.length === 0}
        aria-label="选择模型"
        title={value}
        className="max-w-[42vw] cursor-pointer truncate rounded-lg border border-slate-200 bg-white px-2 py-1 text-xs font-medium text-ink outline-none transition-colors hover:border-slate-300 focus-visible:ring-2 focus-visible:ring-primary/30 disabled:cursor-not-allowed sm:max-w-none"
      >
        {models.length === 0 && <option value={value}>{value}</option>}
        {models.map((m) => (
          <option key={m} value={m}>
            {m}
          </option>
        ))}
      </select>
    </label>
  );
}
