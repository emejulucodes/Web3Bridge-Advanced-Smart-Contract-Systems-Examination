// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IProposalManager} from "../interfaces/IProposalManager.sol";

contract TreasuryCore {
    address public governor;
    address public timelockExecutor;
    IProposalManager public proposalManager;

    uint256 public constant WITHDRAWAL_LIMIT = 5 ether;

    bool private locked;

    event FundsMoved(address indexed target, uint256 value);
    event TimelockExecutorSet(address indexed timelock);

    modifier onlyGovernor() {
        require(msg.sender == governor, "only governor");
        _;
    }

    modifier onlyTimelock() {
        require(msg.sender == timelockExecutor, "only timelock");
        _;
    }

    modifier nonReentrant() {
        require(!locked, "reentrancy");
        locked = true;
        _;
        locked = false;
    }

    constructor(address _governor, address _proposalManager) {
        require(_governor != address(0), "bad governor");
        governor = _governor;
        proposalManager = IProposalManager(_proposalManager);
    }

    receive() external payable {}

    function setTimelockExecutor(address _timelockExecutor) external onlyGovernor {
        timelockExecutor = _timelockExecutor;
        emit TimelockExecutorSet(_timelockExecutor);
    }

    function executeProposalCall(uint256 proposalId) external onlyTimelock nonReentrant {
        IProposalManager.Proposal memory proposal = proposalManager.getProposal(proposalId);

        require(proposal.proposer != address(0), "missing proposal");
        require(proposal.status == IProposalManager.ProposalStatus.Executed, "bad status");
        require(proposal.value <= WITHDRAWAL_LIMIT, "over withdrawal limit");

        (bool ok, ) = proposal.target.call{value: proposal.value}(proposal.data);
        require(ok, "call failed");

        emit FundsMoved(proposal.target, proposal.value);
    }
}
