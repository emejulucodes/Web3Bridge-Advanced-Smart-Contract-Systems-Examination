// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IProposalManager {
    enum ProposalStatus {
        Pending,
        Approved,
        Canceled,
        Queued,
        Executed
    }

    struct Proposal {
        address proposer;
        address target;
        uint256 value;
        bytes data;
        uint256 timestamp;
        ProposalStatus status;
    }

    function getProposal(uint256 proposalId) external view returns (Proposal memory);

    function setProposalStatus(uint256 proposalId, ProposalStatus newStatus) external;
}
