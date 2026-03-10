// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

library MerkleVerifier {
    function verify(bytes32[] memory proof, bytes32 root, bytes32 leaf) internal pure returns (bool) {
        bytes32 computed = leaf;

        for (uint256 i = 0; i < proof.length; i++) {
            bytes32 next = proof[i];
            if (computed <= next) {
                computed = keccak256(abi.encodePacked(computed, next));
            } else {
                computed = keccak256(abi.encodePacked(next, computed));
            }
        }

        return computed == root;
    }
}
