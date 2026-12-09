# limit-order-book

A self-contained Solidity limit order book for learning. Makers place buy or sell orders with escrowed ETH; cancelling returns the escrow. Buy orders escrow `price * amount`, sell orders escrow `amount`, and matching is intentionally out of scope.

The contract has no imports and targets solc 0.8.20 or newer.

Compile the contract and write ABI/bin artifacts:

```sh
python3 scripts/compile.py
```
