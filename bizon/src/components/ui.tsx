import type { ComponentProps, ReactNode } from "react";

const cx = (...parts: (string | false | null | undefined)[]) => parts.filter(Boolean).join(" ");

const fieldBase =
  "block w-full rounded-lg border border-line bg-surface px-3 py-2.5 text-base text-ink placeholder:text-brand-300 " +
  "focus:border-brand-600 focus:outline-none focus:ring-2 focus:ring-brand-600/20 disabled:opacity-60";

export function Button({
  variant = "primary",
  className,
  ...props
}: ComponentProps<"button"> & { variant?: "primary" | "secondary" | "ghost" }) {
  return (
    <button
      {...props}
      className={cx(
        "inline-flex min-h-11 items-center justify-center gap-2 rounded-lg px-4 py-2.5 text-base font-medium transition-colors",
        "focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-600 disabled:cursor-not-allowed disabled:opacity-60",
        variant === "primary" && "bg-brand-600 text-white hover:bg-brand-700",
        variant === "secondary" && "border border-line bg-surface text-ink hover:bg-brand-50",
        variant === "ghost" && "text-brand-600 hover:bg-brand-50",
        className,
      )}
    />
  );
}

export const buttonClass = (variant: "primary" | "secondary" | "ghost" = "primary") =>
  cx(
    "inline-flex min-h-11 items-center justify-center rounded-lg px-4 py-2.5 text-base font-medium transition-colors",
    variant === "primary" && "bg-brand-600 text-white hover:bg-brand-700",
    variant === "secondary" && "border border-line bg-surface text-ink hover:bg-brand-50",
    variant === "ghost" && "text-brand-600 hover:bg-brand-50",
  );

export function Input({ className, ...props }: ComponentProps<"input">) {
  return <input {...props} className={cx(fieldBase, className)} />;
}

export function Textarea({ className, ...props }: ComponentProps<"textarea">) {
  return <textarea {...props} className={cx(fieldBase, "min-h-28", className)} />;
}

export function Select({ className, ...props }: ComponentProps<"select">) {
  return <select {...props} className={cx(fieldBase, className)} />;
}

export function Field({
  label,
  hint,
  optionalLabel,
  htmlFor,
  children,
}: {
  label: string;
  hint?: string;
  optionalLabel?: string;
  htmlFor?: string;
  children: ReactNode;
}) {
  return (
    <div className="space-y-1.5">
      <label htmlFor={htmlFor} className="flex items-baseline justify-between text-sm font-medium text-ink">
        <span>{label}</span>
        {optionalLabel && <span className="text-xs font-normal text-muted">{optionalLabel}</span>}
      </label>
      {children}
      {hint && <p className="text-sm text-muted">{hint}</p>}
    </div>
  );
}

export function Alert({ tone = "error", children }: { tone?: "error" | "info"; children: ReactNode }) {
  return (
    <div
      role={tone === "error" ? "alert" : "status"}
      className={cx(
        "rounded-lg border px-3 py-2.5 text-sm",
        tone === "error" && "border-red-200 bg-red-50 text-danger",
        tone === "info" && "border-brand-200 bg-brand-50 text-brand-700",
      )}
    >
      {children}
    </div>
  );
}

export function Card({ className, ...props }: ComponentProps<"div">) {
  return <div {...props} className={cx("rounded-xl border border-line bg-surface p-5 shadow-sm", className)} />;
}

/** A checkbox or radio rendered as a tappable chip. */
export function Chip({
  type = "checkbox",
  checked,
  onChange,
  disabled,
  children,
}: {
  type?: "checkbox" | "radio";
  checked: boolean;
  onChange: () => void;
  disabled?: boolean;
  children: ReactNode;
}) {
  return (
    <label
      className={cx(
        "inline-flex min-h-11 cursor-pointer select-none items-center gap-2 rounded-full border px-4 py-2 text-sm transition-colors",
        checked ? "border-brand-600 bg-brand-600 text-white" : "border-line bg-surface text-ink hover:bg-brand-50",
        disabled && !checked && "cursor-not-allowed opacity-50",
        "has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-offset-2 has-[:focus-visible]:outline-brand-600",
      )}
    >
      <input
        type={type}
        checked={checked}
        onChange={onChange}
        disabled={disabled && !checked}
        className="sr-only"
      />
      {children}
    </label>
  );
}
