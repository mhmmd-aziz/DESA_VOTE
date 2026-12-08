// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract ElectionAudit {
    // Mapping to store vote hashes
    // Maps a unique identifier (like the internal Vote ID or a generated transaction ID) to the vote hash
    mapping(uint256 => string) public voteHashes;

    event VoteHashStored(uint256 indexed voteId, string voteHash, uint256 timestamp);

    address public admin;

    constructor() {
        admin = msg.sender;
    }

    modifier onlyAdmin() {
        require(msg.sender == admin, "Only admin can store hashes");
        _;
    }

    function storeVoteHash(uint256 voteId, string memory voteHash) public onlyAdmin {
        require(bytes(voteHashes[voteId]).length == 0, "Hash for this vote already exists");
        voteHashes[voteId] = voteHash;
        emit VoteHashStored(voteId, voteHash, block.timestamp);
    }

    function verifyVoteHash(uint256 voteId, string memory voteHash) public view returns (bool) {
        return keccak256(abi.encodePacked(voteHashes[voteId])) == keccak256(abi.encodePacked(voteHash));
    }
}
