# Spend Guard

A small on-chain spend-policy primitive for AI agents and apps that move stablecoins on Arbitrum.

One policy sets three hard limits that an agent cannot talk its way around:

- **Period cap**: a maximum amount per period (default 24 hours).
- **Destination allowlist**: payments only to addresses the owner approved.
- **Emergency pause**: the owner or a guardian can stop every payment.

`contracts/SpendGuard.sol` does not move funds. It is a policy check that a router or payment tool calls before a transfer (`checkAndRecord`), plus a read-only `preview`.

## Status

Prototype. Not audited. Not deployed to any network. No wallet, key or seed phrase is in this repo.

- Solidity source: `contracts/SpendGuard.sol` (pragma 0.8.24). It has not been compiled with `solc` or `forge` yet.
- Tests: a pure-Python simulator that mirrors the policy (6 tests). The simulator checks the policy logic, not the Solidity bytecode.
- Demo: `demo/index.html`, a static fixture page with allow and deny decisions. No wallet connect.

## Run locally

```bash
python3 -m unittest test/test_spend_guard.py
python3 -m http.server 8765 --directory demo   # then open http://127.0.0.1:8765/
```

## Roadmap

1. Foundry port and compile, with Solidity tests.
2. Deploy to Arbitrum Sepolia.
3. Reference integration: an agent payment tool that calls `checkAndRecord` before every transfer.
4. Independent review before any mainnet use.

## License

MIT. See `LICENSE`.
