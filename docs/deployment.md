# Deployment checklist

1. Install solc 0.8.20 or newer.
2. Compile the contract with `python3 scripts/compile.py`.
3. Deploy `LimitOrderBook` with no constructor arguments.
4. Read `bookStats()` and record the owner and limits.
5. Tighten limits with `setLimits` if the defaults are too wide.
6. Keep `setPaused(true)` available for emergency stops.
7. Test `place` and `cancel` on a test network.
8. Confirm `receive()` rejects direct ETH transfers.
9. Publish the ABI from `build/LimitOrderBook.abi.json`.
10. Note that matching and settlement are out of scope.
