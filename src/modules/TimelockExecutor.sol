// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IProposalManager} from "../interfaces/IProposalManager.sol";
import {ITreasuryCore} from "../interfaces/ITreasuryCore.sol";

contract TimelockExecutor {
    uint256 public constant DELAY = 1 days;

    address public governor;
    IProposalManager public proposalManager;
    ITreasuryCore public treasuryCore;

    mapping(uint256 => uint256) public queuedAt;
    mapping(uint256 => bool) public executed;

    event ProposalQueued(uint256 indexed proposalId, uint256 executeAfter);
    event ProposalExecuted(uint256 indexed proposalId);

    modifier onlyGovernor() {
        require(msg.sender == governor, "only governor");
        _;
    }

    constructor(address _governor, address _proposalManager, address _treasuryCore) {
        require(_governor != address(0), "bad governor");
        governor = _governor;
        proposalManager = IProposalManager(_proposalManager);
        treasuryCore = ITreasuryCore(_treasuryCore);
    }

    function queueProposal(uint256 proposalId) external onlyGovernor {
        IProposalManager.Proposal memory proposal = proposalManager.getProposal(proposalId);

        require(proposal.proposer != address(0), "missing proposal");
        require(proposal.status == IProposalManager.ProposalStatus.Approved, "not approved");
        require(queuedAt[proposalId] == 0, "already queued");

        uint256 executeAfter = block.timestamp + DELAY;
        queuedAt[proposalId] = executeAfter;

        proposalManager.setProposalStatus(proposalId, IProposalManager.ProposalStatus.Queued);

        emit ProposalQueued(proposalId, executeAfter);
    }

    function executeProposal(uint256 proposalId) external {
        require(!executed[proposalId], "already executed");

        uint256 executeAfter = queuedAt[proposalId];
        require(executeAfter != 0, "not queued");
        require(block.timestamp >= executeAfter, "timelock active");

        IProposalManager.Proposal memory proposal = proposalManager.getProposal(proposalId);
        require(proposal.status == IProposalManager.ProposalStatus.Queued, "not queued status");

        executed[proposalId] = true;
        proposalManager.setProposalStatus(proposalId, IProposalManager.ProposalStatus.Executed);

        treasuryCore.executeProposalCall(proposalId);

        emit ProposalExecuted(proposalId);
    }
}
