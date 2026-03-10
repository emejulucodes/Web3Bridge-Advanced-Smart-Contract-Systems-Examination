// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ProposalManager} from "src/modules/ProposalManager.sol";
import {TimelockExecutor} from "src/modules/TimelockExecutor.sol";
import {RewardDistributor} from "src/modules/RewardDistributor.sol";
import {TreasuryCore} from "src/core/TreasuryCore.sol";
import {Authorization} from "src/libraries/Authorization.sol";
import {IProposalManager} from "src/interfaces/IProposalManager.sol";

contract AresSystemTest is Test {
    ProposalManager internal proposalManager;
    TimelockExecutor internal timelock;
    RewardDistributor internal distributor;
    TreasuryCore internal treasury;

    uint256 internal governorPk = 11;
    address internal governor;

    uint256 internal proposerPk = 22;
    address internal proposer;

    address internal user1 = address(0xAA01);
    address internal user2 = address(0xAA02);

    bytes32 internal leaf1;
    bytes32 internal leaf2;
    bytes32 internal root;

    function setUp() public {
        governor = vm.addr(governorPk);
        proposer = vm.addr(proposerPk);

        leaf1 = keccak256(abi.encodePacked(user1, uint256(1 ether)));
        leaf2 = keccak256(abi.encodePacked(user2, uint256(2 ether)));
        root = _hashPair(leaf1, leaf2);

        vm.startPrank(governor);
        proposalManager = new ProposalManager(governor);
        treasury = new TreasuryCore(governor, address(proposalManager));
        timelock = new TimelockExecutor(governor, address(proposalManager), address(treasury));
        distributor = new RewardDistributor(governor, root);
        proposalManager.setTimelockExecutor(address(timelock));
        treasury.setTimelockExecutor(address(timelock));
        vm.stopPrank();

        vm.deal(address(treasury), 20 ether);
        vm.deal(address(distributor), 10 ether);
    }

    function testCreateProposal() public {
        address payable receiver = payable(address(0xBEEF));

        vm.prank(proposer);
        uint256 proposalId = proposalManager.createProposal(receiver, 1 ether, "");

        IProposalManager.Proposal memory p = proposalManager.getProposal(proposalId);
        assertEq(p.proposer, proposer);
        assertEq(p.target, receiver);
        assertEq(p.value, 1 ether);
        assertEq(uint256(p.status), uint256(IProposalManager.ProposalStatus.Pending));
    }

    function testApproveProposal() public {
        uint256 proposalId = _createSimpleProposal();
        _approveAsGovernor(proposalId);

        IProposalManager.Proposal memory p = proposalManager.getProposal(proposalId);
        assertEq(uint256(p.status), uint256(IProposalManager.ProposalStatus.Approved));
        assertEq(proposalManager.nonces(governor), 1);
    }

    function testQueueAndExecuteAfterDelay() public {
        Receiver target = new Receiver();
        uint256 proposalId = _createProposalWithCall(address(target), 1 ether, abi.encodeWithSignature("ping()"));

        _approveAsGovernor(proposalId);

        vm.prank(governor);
        timelock.queueProposal(proposalId);

        vm.warp(block.timestamp + 1 days + 1);
        timelock.executeProposal(proposalId);

        assertEq(target.wasCalled(), true);
        assertEq(address(target).balance, 1 ether);

        IProposalManager.Proposal memory p = proposalManager.getProposal(proposalId);
        assertEq(uint256(p.status), uint256(IProposalManager.ProposalStatus.Executed));
    }

    function testClaimRewardsWithValidProof() public {
        bytes32[] memory proof = new bytes32[](1);
        proof[0] = leaf2;

        uint256 beforeBal = user1.balance;

        vm.prank(user1);
        distributor.claimReward(1 ether, proof);

        assertEq(distributor.claimed(user1), true);
        assertEq(user1.balance, beforeBal + 1 ether);
    }

    function testRevertExecuteBeforeTimelock() public {
        uint256 proposalId = _createSimpleProposal();
        _approveAsGovernor(proposalId);

        vm.prank(governor);
        timelock.queueProposal(proposalId);

        vm.expectRevert("timelock active");
        timelock.executeProposal(proposalId);
    }

    function testRevertReplaySignature() public {
        uint256 proposal1 = _createSimpleProposal();
        _approveAsGovernor(proposal1);

        vm.warp(block.timestamp + 1 hours + 1);
        uint256 proposal2 = _createSimpleProposal();

        uint256 currentNonce = proposalManager.nonces(governor);
        bytes32 digest = _approvalDigest(proposal2, currentNonce, address(proposalManager), block.chainid);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(governorPk, digest);

        vm.prank(governor);
        proposalManager.approveProposal(proposal2, v, r, s);

        vm.expectRevert("not pending");
        vm.prank(governor);
        proposalManager.approveProposal(proposal2, v, r, s);
    }

    function testRevertInvalidSignature() public {
        uint256 proposalId = _createSimpleProposal();

        uint256 wrongPk = 33;
        bytes32 digest = _approvalDigest(proposalId, 0, address(proposalManager), block.chainid);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(wrongPk, digest);

        vm.expectRevert("invalid signature");
        vm.prank(governor);
        proposalManager.approveProposal(proposalId, v, r, s);
    }

    function testRevertDoubleRewardClaim() public {
        bytes32[] memory proof = new bytes32[](1);
        proof[0] = leaf2;

        vm.prank(user1);
        distributor.claimReward(1 ether, proof);

        vm.expectRevert("already claimed");
        vm.prank(user1);
        distributor.claimReward(1 ether, proof);
    }

    function testRevertInvalidMerkleProof() public {
        bytes32[] memory proof = new bytes32[](1);
        proof[0] = bytes32(uint256(12345));

        vm.expectRevert("bad proof");
        vm.prank(user1);
        distributor.claimReward(1 ether, proof);
    }

    function testRevertExecuteSameProposalTwice() public {
        uint256 proposalId = _createSimpleProposal();
        _approveAsGovernor(proposalId);

        vm.prank(governor);
        timelock.queueProposal(proposalId);

        vm.warp(block.timestamp + 1 days + 1);
        timelock.executeProposal(proposalId);

        vm.expectRevert("already executed");
        timelock.executeProposal(proposalId);
    }

    function testReentrancyAttackAttemptFails() public {
        Receiver safeReceiver = new Receiver();
        ReentrantTarget attacker = new ReentrantTarget(address(timelock));

        uint256 proposal1 = _createProposalWithCall(address(attacker), 1 ether, abi.encodeWithSignature("attack()"));
        _approveAsGovernor(proposal1);
        vm.prank(governor);
        timelock.queueProposal(proposal1);

        vm.warp(block.timestamp + 1 hours + 1);

        uint256 proposal2 = _createProposalWithCall(address(safeReceiver), 1 ether, abi.encodeWithSignature("ping()"));
        _approveAsGovernor(proposal2);
        vm.prank(governor);
        timelock.queueProposal(proposal2);

        attacker.setAttackProposal(proposal2);

        vm.warp(block.timestamp + 1 days + 1);
        timelock.executeProposal(proposal1);

        // Reentrant call to execute proposal2 should fail due to lock,
        // so proposal2 should still be queued.
        IProposalManager.Proposal memory p2 = proposalManager.getProposal(proposal2);
        assertEq(uint256(p2.status), uint256(IProposalManager.ProposalStatus.Queued));
        assertEq(safeReceiver.wasCalled(), false);
    }

    function testRevertProposalReplay() public {
        uint256 proposalId = _createSimpleProposal();
        _approveAsGovernor(proposalId);

        bytes32 digest = _approvalDigest(proposalId, 1, address(proposalManager), block.chainid);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(governorPk, digest);

        vm.expectRevert("not pending");
        vm.prank(governor);
        proposalManager.approveProposal(proposalId, v, r, s);
    }

    function _createSimpleProposal() internal returns (uint256) {
        Receiver target = new Receiver();
        return _createProposalWithCall(address(target), 1 ether, abi.encodeWithSignature("ping()"));
    }

    function _createProposalWithCall(address target, uint256 value, bytes memory data) internal returns (uint256) {
        vm.prank(proposer);
        return proposalManager.createProposal(target, value, data);
    }

    function _approveAsGovernor(uint256 proposalId) internal {
        uint256 nonce = proposalManager.nonces(governor);
        bytes32 digest = _approvalDigest(proposalId, nonce, address(proposalManager), block.chainid);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(governorPk, digest);

        vm.prank(governor);
        proposalManager.approveProposal(proposalId, v, r, s);
    }

    function _approvalDigest(
        uint256 proposalId,
        uint256 nonce,
        address manager,
        uint256 chainId
    ) internal pure returns (bytes32) {
        bytes32 hash = Authorization.buildApprovalHash(proposalId, nonce, manager, chainId);
        return Authorization.toEthSignedMessageHash(hash);
    }

    function _hashPair(bytes32 a, bytes32 b) internal pure returns (bytes32) {
        if (a <= b) {
            return keccak256(abi.encodePacked(a, b));
        }
        return keccak256(abi.encodePacked(b, a));
    }
}

contract Receiver {
    bool public wasCalled;

    function ping() external payable {
        wasCalled = true;
    }

    receive() external payable {}
}

contract ReentrantTarget {
    TimelockExecutor public timelock;
    uint256 public attackProposal;

    constructor(address _timelock) {
        timelock = TimelockExecutor(_timelock);
    }

    function setAttackProposal(uint256 proposalId) external {
        attackProposal = proposalId;
    }

    function attack() external payable {
        // We try to execute another proposal while one execution is in progress.
        // If reentrancy guard works, this should fail inside TreasuryCore.
        try timelock.executeProposal(attackProposal) {
            // no-op
        } catch {
            // no-op
        }
    }
}
