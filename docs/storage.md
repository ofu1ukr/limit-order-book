# Storage and gas notes

Each order is stored in a struct in `_orders`. The mapping key is a monotonically increasing id, so order ids are stable and easy to inspect in tests.

## Storage layout

- `owner`, `paused`, and the three limits are packed into a few slots.
- `orderCount` and `openOrderCount` are plain counters.
- `_orders[id]` stores maker, side, price, amount, escrow, and open flag.
- `openOrdersOf[maker]` limits per-maker exposure.

## Gas observations

- `place` writes a new struct and increments two counters.
- `cancel` clears the escrow field and marks the order closed before sending ETH.
- `getOrders` is a view helper; it costs no gas when called externally.
- `bestBid` and `bestAsk` scan all orders, so they are intended for off-chain reads.

## Learning checks

- Confirm a buy escrows `price * amount`.
- Confirm a sell escrows `amount`.
- Confirm cancel refunds the exact escrow once.
