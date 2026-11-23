'use client';

import { useChainId } from 'wagmi';
import { explorerTx } from '@/lib/chains';
import { shortAddr } from '@/lib/format';

export function TxNote({ text }: { text: string }) {
  const chainId = useChainId();
  if (!text) return null;

  const match = /0x[0-9a-fA-F]{64}/.exec(text);
  const hash = match?.[0];
  const url = hash ? explorerTx(chainId, hash) : undefined;
  if (!match || !hash || !url) {
    return (
      <p className="break-all text-[13px] text-muted" role="status">
        {text}
      </p>
    );
  }

  const start = match.index;
  return (
    <p className="break-all text-[13px] text-muted" role="status">
      {text.slice(0, start)}
      <a href={url} target="_blank" rel="noreferrer" className="nav-link text-accent">
        {shortAddr(hash)}
      </a>
      {text.slice(start + hash.length)}
    </p>
  );
}
