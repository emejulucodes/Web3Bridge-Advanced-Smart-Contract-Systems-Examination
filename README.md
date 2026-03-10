# ARES Protocol - Modular Treasury Execution 


The design uses small modules for:

- proposal management
- signature-based approval with nonce replay protection
- timelocked execution
- treasury call execution with withdrawal limit
- Merkle-based contributor reward claims

The code is intentionally simple and readable for coursework practice.

## Project Structure

- `src/modules/ProposalManager.sol`
- `src/modules/TimelockExecutor.sol`
- `src/modules/RewardDistributor.sol`
- `src/core/TreasuryCore.sol`
- `src/core/AresTreasurySystem.sol`
- `src/libraries/Authorization.sol`
- `src/libraries/MerkleVerifier.sol`
- `test/AresSystem.t.sol`
- `script/DeployAres.s.sol`

## Main Security Features

- Simple reentrancy lock in treasury execution.
- Signature replay protection using `nonces` mapping.
- Timelock enforcement (`1 day`) before proposal execution.
- Proposal state checks across lifecycle.
- Double claim prevention in rewards (`claimed[address]`).
- Basic proposal cooldown and withdrawal limit controls.

## Build and Test

Run from project root:

```bash
forge build
forge test -vv
```

## Optional Script Run

```bash
forge script script/DeployAres.s.sol:DeployAresScript --rpc-url <RPC_URL> --private-key <PRIVATE_KEY> --broadcast
```

## Extra Documentation

- `ARCHITECTURE.md` explains module layout and proposal lifecycle.
- `SECURITY.md` explains threat model, protections, and remaining risks.
