import Link from 'next/link';
import { buttonVariants } from '@/components/ui/button';
import { deployments } from '@/lib/addresses';
import { PROJECT_NAME, PROJECT_TAGLINE } from '@/lib/brand';
import { shortAddr } from '@/lib/format';

export default function Home() {
  const sepolia = deployments[11155111];

  return (
    <section className="space-y-6 py-10">
      <h1 className="max-w-3xl text-4xl font-semibold tracking-tight">{PROJECT_NAME}</h1>
      <p className="max-w-2xl text-lg text-muted">{PROJECT_TAGLINE}</p>
      <div className="flex flex-wrap items-start gap-4">
        <Link href="/pools" className={buttonVariants({ size: 'lg' })}>
          Browse pools
        </Link>
        {sepolia?.defaultPoolId ? (
          <div className="space-y-2">
            <Link
              href={`/pool/${sepolia.defaultPoolId}`}
              className={buttonVariants({ size: 'lg' })}
            >
              Open the Sepolia pool
            </Link>
            <p className="text-sm text-muted">
              Hook{' '}
              <a
                href={`https://sepolia.etherscan.io/address/${sepolia.hook}`}
                target="_blank"
                rel="noreferrer"
                className="underline"
              >
                {shortAddr(sepolia.hook)}
              </a>
            </p>
          </div>
        ) : null}
      </div>
    </section>
  );
}
