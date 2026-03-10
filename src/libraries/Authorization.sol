// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

library Authorization {
    function toEthSignedMessageHash(bytes32 hash) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked("\x19Ethereum Signed Message:\n32", hash));
    }

    function recover(bytes32 ethSignedHash, uint8 v, bytes32 r, bytes32 s) internal pure returns (address) {
        return ecrecover(ethSignedHash, v, r, s);
    }

    function buildApprovalHash(
        uint256 proposalId,
        uint256 nonce,
        address manager,
        uint256 chainId
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked("ARES_APPROVAL", proposalId, nonce, manager, chainId));
    }
}
