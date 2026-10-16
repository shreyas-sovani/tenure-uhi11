import Link from 'next/link';
import { buttonVariants } from '@/components/ui/button';
import { PROJECT_NAME, PROJECT_TAGLINE } from '@/lib/brand';

export default function Home() {
  return (
    <section className="space-y-6 py-10">
      <h1 className="max-w-3xl text-4xl font-semibold tracking-tight">{PROJECT_NAME}</h1>
      <p className="max-w-2xl text-lg text-muted">{PROJECT_TAGLINE}</p>
      <Link href="/pools" className={buttonVariants({ size: 'lg' })}>
        Browse pools
      </Link>
    </section>
  );
}
