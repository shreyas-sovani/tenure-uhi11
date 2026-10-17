export type FlowPreset = 'gentle' | 'fast';

export interface FlowControl {
  running: boolean;
  preset: FlowPreset | 'stopped';
  scale: string;
  speed: number;
}

export const PRESETS: Record<FlowPreset, { scale: string; speed: number }> = {
  gentle: { scale: '0.01', speed: 20 },
  fast: { scale: '0.05', speed: 200 },
};

export function reduceControl(
  state: FlowControl,
  cmd: { op: 'start'; preset: FlowPreset } | { op: 'stop' },
): FlowControl {
  if (cmd.op === 'stop') return { ...state, running: false, preset: 'stopped' };
  const p = PRESETS[cmd.preset];
  return { running: true, preset: cmd.preset, scale: p.scale, speed: p.speed };
}

export const initialControl = (): FlowControl => ({
  running: false,
  preset: 'stopped',
  scale: '0.01',
  speed: 20,
});
