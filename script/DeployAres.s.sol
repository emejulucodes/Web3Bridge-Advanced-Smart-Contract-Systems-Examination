// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script} from "forge-std/Script.sol";
import {AresTreasurySystem} from "src/core/AresTreasurySystem.sol";

contract DeployAresScript is Script {
    function run() external returns (AresTreasurySystem system) {
        vm.startBroadcast();

        system = new AresTreasurySystem(bytes32(0));

        vm.stopBroadcast();
    }
}
