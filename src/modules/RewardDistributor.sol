// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {MerkleVerifier} from "../libraries/MerkleVerifier.sol";

contract RewardDistributor {
    address public governor;
    bytes32 public merkleRoot;

    mapping(address => bool) public claimed;

    event Claimed(address indexed user, uint256 amount);
    event MerkleRootUpdated(bytes32 oldRoot, bytes32 newRoot);

    modifier onlyGovernor() {
        require(msg.sender == governor, "only governor");
        _;
    }

    constructor(address _governor, bytes32 _root) {
        require(_governor != address(0), "bad governor");
        governor = _governor;
        merkleRoot = _root;
    }

    receive() external payable {}

    function updateMerkleRoot(bytes32 newRoot) external onlyGovernor {
        bytes32 oldRoot = merkleRoot;
        merkleRoot = newRoot;
        emit MerkleRootUpdated(oldRoot, newRoot);
    }

    function claimReward(uint256 amount, bytes32[] calldata proof) external {
        require(!claimed[msg.sender], "already claimed");

        bytes32 leaf = keccak256(abi.encodePacked(msg.sender, amount));
        require(MerkleVerifier.verify(proof, merkleRoot, leaf), "bad proof");

        claimed[msg.sender] = true;

        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "transfer failed");

        emit Claimed(msg.sender, amount);
    }
}
