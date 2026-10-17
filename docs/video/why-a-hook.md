# Why a hook

One slide.

A vault next to the pool can take deposits and can even hold a position. It cannot:

- stop everyone else from minting liquidity in the same pool
- see the swap before it happens and price it
- score a manager on the pool's own fee growth, on the same path as the depositor
- move a depositor from one manager to another without a swap

Tenure's hook owns the positions, rejects other mints, and settles the ladder inside the pool. That is the job a router or a vault cannot do.
