// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Authorization} from "../libraries/Authorization.sol";
import {IProposalManager} from "../interfaces/IProposalManager.sol";

contract ProposalManager is IProposalManager {
    using Authorization for bytes32;

    address public governor;
    address public timelockExecutor;
    uint256 public proposalCount;
    uint256 public constant PROPOSAL_COOLDOWN = 1 hours;

    mapping(address => bool) public isApprover;
    mapping(address => uint256) public nonces;
    mapping(address => uint256) public lastProposalAt;
    mapping(uint256 => Proposal) private proposals;

    event ProposalCreated(uint256 indexed proposalId, address indexed proposer, address indexed target, uint256 value);
    event ProposalApproved(uint256 indexed proposalId, address indexed approver, uint256 nonceUsed);
    event ProposalCanceled(uint256 indexed proposalId);
    event ProposalStatusUpdated(uint256 indexed proposalId, ProposalStatus status);
    event ApproverUpdated(address indexed approver, bool allowed);

    modifier onlyGovernor() {
        require(msg.sender == governor, "only governor");
        _;
    }

    modifier onlyTimelock() {
        require(msg.sender == timelockExecutor, "only timelock");
        _;
    }

    constructor(address _governor) {
        require(_governor != address(0), "bad governor");
        governor = _governor;
        isApprover[_governor] = true;
    }

    function setTimelockExecutor(address _timelockExecutor) external onlyGovernor {
        timelockExecutor = _timelockExecutor;
    }

    function setApprover(address approver, bool allowed) external onlyGovernor {
        isApprover[approver] = allowed;
        emit ApproverUpdated(approver, allowed);
    }

    function createProposal(address target, uint256 value, bytes calldata data) external returns (uint256 proposalId) {
        require(target != address(0), "bad target");
        uint256 lastTime = lastProposalAt[msg.sender];
        if (lastTime != 0) {
            require(block.timestamp >= lastTime + PROPOSAL_COOLDOWN, "cooldown active");
        }

        proposalId = ++proposalCount;
        proposals[proposalId] = Proposal({
            proposer: msg.sender,
            target: target,
            value: value,
            data: data,
            timestamp: block.timestamp,
            status: ProposalStatus.Pending
        });

        lastProposalAt[msg.sender] = block.timestamp;

        emit ProposalCreated(proposalId, msg.sender, target, value);
    }

    function approveProposal(uint256 proposalId, uint8 v, bytes32 r, bytes32 s) external {
        Proposal storage proposal = proposals[proposalId];
        require(proposal.proposer != address(0), "missing proposal");
        require(proposal.status == ProposalStatus.Pending, "not pending");

        uint256 nonce = nonces[msg.sender];
        bytes32 innerHash = Authorization.buildApprovalHash(proposalId, nonce, address(this), block.chainid);
        bytes32 signedHash = innerHash.toEthSignedMessageHash();
        address signer = Authorization.recover(signedHash, v, r, s);

        require(signer == msg.sender, "invalid signature");
        require(isApprover[signer], "not approver");

        nonces[msg.sender] = nonce + 1;
        proposal.status = ProposalStatus.Approved;

        emit ProposalApproved(proposalId, signer, nonce);
    }

    function cancelProposal(uint256 proposalId) external {
        Proposal storage proposal = proposals[proposalId];
        require(proposal.proposer != address(0), "missing proposal");
        require(proposal.status == ProposalStatus.Pending || proposal.status == ProposalStatus.Approved, "cannot cancel");
        require(msg.sender == proposal.proposer || msg.sender == governor, "not allowed");

        proposal.status = ProposalStatus.Canceled;
        emit ProposalCanceled(proposalId);
    }

    function setProposalStatus(uint256 proposalId, ProposalStatus newStatus) external onlyTimelock {
        Proposal storage proposal = proposals[proposalId];
        require(proposal.proposer != address(0), "missing proposal");

        proposal.status = newStatus;
        emit ProposalStatusUpdated(proposalId, newStatus);
    }

    function getProposal(uint256 proposalId) external view returns (Proposal memory) {
        return proposals[proposalId];
    }
}
