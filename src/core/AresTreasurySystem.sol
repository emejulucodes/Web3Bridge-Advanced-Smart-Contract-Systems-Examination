// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ProposalManager} from "../modules/ProposalManager.sol";
import {TimelockExecutor} from "../modules/TimelockExecutor.sol";
import {RewardDistributor} from "../modules/RewardDistributor.sol";
import {TreasuryCore} from "./TreasuryCore.sol";

contract AresTreasurySystem {
    address public governor;

    ProposalManager public proposalManager;
    TimelockExecutor public timelockExecutor;
    RewardDistributor public rewardDistributor;
    TreasuryCore public treasuryCore;

    constructor(bytes32 rewardRoot) {
        governor = msg.sender;

        proposalManager = new ProposalManager(msg.sender);
        treasuryCore = new TreasuryCore(msg.sender, address(proposalManager));
        timelockExecutor = new TimelockExecutor(msg.sender, address(proposalManager), address(treasuryCore));
        rewardDistributor = new RewardDistributor(msg.sender, rewardRoot);

        proposalManager.setTimelockExecutor(address(timelockExecutor));
        treasuryCore.setTimelockExecutor(address(timelockExecutor));
    }

    receive() external payable {}
}
