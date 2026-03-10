# SECURITY NOTES (ARES Protocol Student Version)

This document explains security thinking for my ARES Protocol modular treasury project.

## Threat Model Summary

Main assets and sensitive actions:

- ETH held by `TreasuryCore`
- ETH held by `RewardDistributor`
- Proposal approvals and execution permissions
- Merkle root updates for contributor rewards

Main attacker goals:

- execute treasury calls without proper governance flow
- replay old signatures to approve proposals repeatedly
- execute proposals before timelock delay
- claim rewards multiple times
- bypass Merkle proof checks
- exploit reentrancy during execution

## Contract-by-Contract Security

### 1. ProposalManager

Important checks:

- proposal existence check (`proposer != address(0)`)
- status checks (`Pending`, `Approved`, etc.)
- cancellation permission (only proposer or governor)
- proposer cooldown (`PROPOSAL_COOLDOWN`)
- nonce tracking with `mapping(address => uint256) nonces`

Attack vector: Signature replay

- If signatures could be reused, attacker could approve unintended proposals.
- Defense:
  - Signed payload includes nonce.
  - Nonce increments after successful approval.
  - Signed payload includes manager address and chain id.

Attack vector: Signature misuse on another chain/contract

- Defense:
  - Hash binds to `address(this)` and `block.chainid`.

Attack vector: Proposal spam

- Defense:
  - 1-hour per-proposer cooldown. This is not perfect anti-spam, but basic friction.

Remaining risk:

- Approver model is simple and centralized (not multi-sig or vote tally).
- If approver key is compromised, malicious proposal can be approved.

### 2. TimelockExecutor

Important checks:

- only governor can queue
- only approved proposals can be queued
- queue timestamp must be set
- `block.timestamp >= queuedAt` to execute
- explicit `executed[proposalId]` replay block

Attack vector: Execute before delay

- Defense:
  - strict timestamp check with constant delay (1 day).

Attack vector: Execute same proposal twice

- Defense:
  - `executed[proposalId]` set true on first execution.

Attack vector: Queue unapproved proposal

- Defense:
  - status must be `Approved`.

Remaining risk:

- Timestamp manipulation by block producers is possible in small windows.
- Usually this is a known EVM property; delay is large enough that tiny drift is not a big issue here.

### 3. TreasuryCore

Important checks:

- only timelock can call `executeProposalCall`
- proposal status must already be `Executed`
- proposal value must be `<= WITHDRAWAL_LIMIT`
- simple reentrancy guard (`locked` boolean)

Attack vector: Unauthorized treasury call

- Defense:
  - hard `onlyTimelock` access control.

Attack vector: Reentrancy during external target call

- Defense:
  - `nonReentrant` modifier around execute function.
  - lock is set before external call and unset after.

Attack vector: Drain treasury with one huge proposal

- Defense:
  - per-proposal withdrawal cap (`WITHDRAWAL_LIMIT`).

Remaining risk:

- Many small proposals can still move large total value over time.
- Governance process should monitor proposal frequency and treasury runway.

### 4. RewardDistributor

Important checks:

- one-time claim with `claimed[address]`
- Merkle proof verification against root
- only governor can update root

Attack vector: Double claim

- Defense:
  - `claimed[msg.sender]` set true before transfer and checked first.

Attack vector: Invalid claim with fake proof

- Defense:
  - `MerkleVerifier.verify()` must reconstruct exact root.

Attack vector: Root replacement abuse

- Defense today:
  - only governor can update root.

Remaining risk:

- Governor can publish malicious root.
- In real systems, root updates should also be timelocked or governed by broad vote.

## Reentrancy Discussion

Two contracts send ETH externally:

- `TreasuryCore` (proposal target calls)
- `RewardDistributor` (claim transfer)

`TreasuryCore` is protected by lock. This is important because it executes arbitrary external target calls.

`RewardDistributor` uses checks-effects-interactions order:

1. verify not claimed
2. verify proof
3. mark claimed true
4. transfer ETH

Even if receiver fallback is malicious, second claim fails because state is already updated.

## Access Control Review

High privilege addresses:

- governor
- approved signers in `ProposalManager`
- timelock executor contract

Security assumptions:

- governor key is secure
- approver keys are secure
- timelock address is set correctly once deployment is done

Potential operational mistake:

- wrong timelock/proposalManager address wiring can break system.
- mitigation: deployment script + post-deploy checks.

## Test Coverage and Security Cases

I added tests for normal flows and negative paths. Important negative checks include:

- execute before timelock
- invalid signature
- signature replay/proposal replay
- invalid Merkle proof
- double reward claim
- execute same proposal twice
- reentrancy attack attempt

These tests do not mathematically prove safety, but they reduce obvious bugs and regressions.

## Known Limitations

This project is a student learning system, so it has limitations:

- No full on-chain voting mechanism.
- No multi-sig approver enforcement.
- No pausable emergency stop.
- No upgradeability.
- No tokenized governance or quorum logic.
- No advanced gas optimizations.

These are deliberate simplifications to keep architecture understandable.

## Suggestions for Future Hardening

If moving toward production, I would add:

1. Multi-signature approval policy.
2. Timelock on root updates and approver changes.
3. Batched proposal constraints and treasury rate limits.
4. Better event monitoring and on-chain analytics hooks.
5. More extensive fuzz and invariant testing.
6. Dedicated emergency pause role with strict limits.
7. Formal threat model updates per release.