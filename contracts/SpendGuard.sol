// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title SpendGuard
/// @notice Local / testnet spend policy: period cap, destination allowlist, pause.
/// @dev No admin key is shipped with this repo. Do not deploy with a production key.
///      Not audited. Intended for Arbitrum testnets and local use; a Stylus port is future work.
contract SpendGuard {
    address public owner;
    address public guardian;
    bool public paused;

    uint256 public periodLength; // seconds, e.g. 1 days
    uint256 public periodCap;    // wei (or token units if used as a policy oracle)

    mapping(address => bool) public allowedDestination;
    mapping(uint256 => uint256) public spentInPeriod; // periodId => spent

    event OwnershipTransferred(address indexed from, address indexed to);
    event GuardianSet(address indexed guardian);
    event Paused(bool paused);
    event CapSet(uint256 periodLength, uint256 periodCap);
    event DestinationAllowed(address indexed dest, bool allowed);
    event SpendRecorded(address indexed spender, address indexed dest, uint256 amount, uint256 periodId, uint256 spentAfter);
    event SpendRejected(address indexed spender, address indexed dest, uint256 amount, string reason);

    error NotOwner();
    error NotOwnerOrGuardian();
    error PausedError();
    error DestNotAllowed();
    error CapExceeded();
    error ZeroAddress();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlyOwnerOrGuardian() {
        if (msg.sender != owner && msg.sender != guardian) revert NotOwnerOrGuardian();
        _;
    }

    constructor(uint256 periodLength_, uint256 periodCap_, address guardian_) {
        owner = msg.sender;
        periodLength = periodLength_ == 0 ? 1 days : periodLength_;
        periodCap = periodCap_;
        guardian = guardian_;
        emit OwnershipTransferred(address(0), msg.sender);
        emit GuardianSet(guardian_);
        emit CapSet(periodLength, periodCap);
    }

    function periodId(uint256 timestamp) public view returns (uint256) {
        return timestamp / periodLength;
    }

    function remaining(uint256 timestamp) public view returns (uint256) {
        uint256 used = spentInPeriod[periodId(timestamp)];
        if (used >= periodCap) return 0;
        return periodCap - used;
    }

    function setGuardian(address g) external onlyOwner {
        guardian = g;
        emit GuardianSet(g);
    }

    function setCap(uint256 periodLength_, uint256 periodCap_) external onlyOwner {
        if (periodLength_ == 0) revert CapExceeded(); // reuse; treat 0 length as invalid
        periodLength = periodLength_;
        periodCap = periodCap_;
        emit CapSet(periodLength_, periodCap_);
    }

    function setDestination(address dest, bool allowed) external onlyOwner {
        if (dest == address(0)) revert ZeroAddress();
        allowedDestination[dest] = allowed;
        emit DestinationAllowed(dest, allowed);
    }

    function setPaused(bool p) external onlyOwnerOrGuardian {
        paused = p;
        emit Paused(p);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    /// @notice Policy check + record. Does not move funds. A router can call this
    ///         before a transfer, or tests can use it as a pure policy oracle.
    function checkAndRecord(address dest, uint256 amount) external returns (bool) {
        (bool ok, string memory reason) = _preview(msg.sender, dest, amount, block.timestamp);
        if (!ok) {
            emit SpendRejected(msg.sender, dest, amount, reason);
            if (keccak256(bytes(reason)) == keccak256("paused")) revert PausedError();
            if (keccak256(bytes(reason)) == keccak256("dest")) revert DestNotAllowed();
            revert CapExceeded();
        }
        uint256 pid = periodId(block.timestamp);
        spentInPeriod[pid] += amount;
        emit SpendRecorded(msg.sender, dest, amount, pid, spentInPeriod[pid]);
        return true;
    }

    function preview(address spender, address dest, uint256 amount, uint256 timestamp)
        external
        view
        returns (bool ok, string memory reason, uint256 remainingAfter)
    {
        (ok, reason) = _preview(spender, dest, amount, timestamp);
        uint256 rem = remaining(timestamp);
        remainingAfter = ok ? rem - amount : rem;
    }

    function _preview(address, address dest, uint256 amount, uint256 timestamp)
        internal
        view
        returns (bool, string memory)
    {
        if (paused) return (false, "paused");
        if (!allowedDestination[dest]) return (false, "dest");
        if (amount > remaining(timestamp)) return (false, "cap");
        return (true, "");
    }
}
