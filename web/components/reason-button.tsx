import { Button } from '@/components/ui/button';

export function ReasonButton({
  label,
  reason,
  disabled,
  onClick,
  type = 'button',
}: {
  label: string;
  reason: string;
  disabled: boolean;
  onClick?: () => void;
  type?: 'button' | 'submit';
}) {
  const reasonId =
    disabled && reason ? `${label.replace(/\s+/g, '-').toLowerCase()}-reason` : undefined;
  return (
    <div className="space-y-1">
      <Button type={type} disabled={disabled} aria-describedby={reasonId} onClick={onClick}>
        {label}
      </Button>
      {disabled && reason ? (
        <p id={reasonId} className="text-xs text-muted">
          {reason}
        </p>
      ) : null}
    </div>
  );
}
