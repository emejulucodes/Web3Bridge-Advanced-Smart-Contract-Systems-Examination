# ARES Protocol Architecture 


## Module Layout

The source is organized in folders under `src/`:

- `src/modules/ProposalManager.sol`
- `src/modules/TimelockExecutor.sol`
- `src/modules/RewardDistributor.sol`
- `src/core/TreasuryCore.sol`
- `src/core/AresTreasurySystem.sol`
- `src/libraries/Authorization.sol`
- `src/libraries/MerkleVerifier.sol`
- `src/interfaces/IProposalManager.sol`
- `src/interfaces/ITreasuryCore.sol`

I used modules so each idea is easier to reason about:

1. `ProposalManager` stores and manages proposals.
2. `TimelockExecutor` puts approved proposals in a queue and enforces time delay.
3. `TreasuryCore` actually sends funds or performs external calls.
4. `RewardDistributor` handles contributor rewards using Merkle proofs.
5. `Authorization` and `MerkleVerifier` are tiny helper libraries for signatures and proofs.
6. `AresTreasurySystem` is just a wiring contract for easier deployment of all parts.

## Proposal Lifecycle

The proposal lifecycle has straightforward statuses:

- `Pending`
- `Approved`
- `Canceled`
- `Queued`
- `Executed`

A proposal is created in `ProposalManager.createProposal()`. The proposal stores:

- proposer
- target
- value
- calldata (`data`)
- timestamp
- status

I added a proposer cooldown (`PROPOSAL_COOLDOWN = 1 hour`) so the same user cannot spam proposals in the same block or very quickly. After create, status is `Pending`.

Approval uses an off-chain signature, checked on-chain in `approveProposal()`. The important part is nonce replay protection:

- `mapping(address => uint256) public nonces;`

When an approver signs, the hash includes proposal id + nonce + manager address + chain id. This means the signature is tied to this contract and chain. After successful approval, nonce increments, so old signatures cannot be reused.

Cancellation can be done by proposer or governor while status is still pending/approved. That gives some safety if a proposal was created by mistake.

## Execution Flow

Execution happens in two stages to enforce time delay:

1. Queue
2. Execute

Queue step:

- Governor calls `TimelockExecutor.queueProposal(proposalId)`.
- Contract checks proposal status is `Approved`.
- Stores `queuedAt[proposalId] = block.timestamp + DELAY` (1 day).
- Sets proposal status to `Queued` in manager.

Execute step:

- Anyone can call `executeProposal()` after delay has passed.
- Contract checks:
  - proposal is queued
  - `block.timestamp >= queuedAt`
  - not already executed
- Marks `executed[proposalId] = true`.
- Sets proposal status to `Executed`.
- Calls `TreasuryCore.executeProposalCall(proposalId)`.

In `TreasuryCore`, it reads the proposal details from `ProposalManager`, checks withdrawal value against `WITHDRAWAL_LIMIT`, and does the external call.

I used a simple reentrancy guard in `TreasuryCore`:

- boolean `locked`
- `nonReentrant` modifier

This avoids nested calls during execution.

## Reward Distribution Design

`RewardDistributor` has a basic Merkle claim system:

- `bytes32 merkleRoot`
- `mapping(address => bool) claimed`

A user claims with amount + proof. Leaf format is:

- `keccak256(abi.encodePacked(user, amount))`

`MerkleVerifier` loops through proof and rebuilds root by hashing sorted pairs. If computed root equals stored root, claim is valid. Then contract marks `claimed[user] = true` and sends ETH.

This is intentionally small and easy to follow. Governance can update root with `updateMerkleRoot()` if a new reward epoch is needed.

## Why This Is Modular

I chose modularity for clarity:

- Proposal logic is isolated from transfer logic.
- Timelock logic is isolated from signature logic.
- Reward logic does not depend on proposal queue.

This helps during testing too. I can test each behavior separately:

- signature checks in manager
- delay checks in timelock
- payout checks in treasury/reward module

If one module has a bug, it is easier to replace without rewriting the entire system.

## Trust Assumptions

This system still has trust assumptions:

1. Governor power is high.
   - Governor sets approvers.
   - Governor queues proposals.
   - Governor can update reward Merkle root.

2. Approver key security matters.
   - If approver private key leaks, attacker might approve malicious proposals.

3. Timelock delay is fixed (1 day).
   - Users rely on this delay to react before execution.

4. External call targets are trusted only by proposal process.
   - Treasury can call arbitrary target from a valid proposal.

5. Merkle root correctness is off-chain responsibility.
   - Contract verifies proof against root, but cannot know if root itself is fair.

