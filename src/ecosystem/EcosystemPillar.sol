// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {IEcosystemPillar} from "./IEcosystemPillar.sol";
import {ISchoolIntegration} from "./ISchoolIntegration.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract EcosystemPillar is IEcosystemPillar {
    /// @notice Immutable reference to the `TheSchool` core contract.
    /// @dev Access control in this pillar relies on this address.
    address public immutable SCHOOL;

    /// @notice Token used for profit distribution / withdrawals.
    /// @dev Set once by `TheSchool.setSchoolToken` during deployment.
    address public schoolToken;

    // Pillar metadata and aggregated metrics.
    string public override pillarName;
    string public override focus;
    uint256 public override totalImpact;
    uint256 public override totalRevenue;
    /// @notice Share of harvested profits that the pillar returns to the school.
    /// @dev Stored as basis points (1/10,000).
    uint16 public override profitShareBps;

    /// @notice Optional allowlist of external “oracle” accounts allowed to record impact.
    /// @dev The school itself is always allowed.
    mapping(address => bool) public approvedOracles;


    mapping(address => uint256) public credits;

    event ImpactRecorded(address indexed actor, string role, uint256 value);
    event PillarFunded(address indexed from, uint256 amount);
    event ProfitShareUpdated(uint16 profitShareBps);
    event ProfitReturned(uint256 amount);
    event OracleUpdated(address indexed oracle, bool allowed);
    event Withdrawal(address indexed recipient, uint256 amount);

    modifier onlySchool() {
        _onlySchool();
        _;
    }

    function _onlySchool() internal view {
        if (msg.sender != SCHOOL) revert();
    }

    modifier onlyOracleOrSchool() {
        _onlyOracleOrSchool();
        _;
    }

    function _onlyOracleOrSchool() internal view {
        if (msg.sender != SCHOOL && !approvedOracles[msg.sender]) revert();
    }

    function school() external view override returns (address) {
        return SCHOOL;
    }

    constructor(address _school, string memory _pillarName, string memory _focus, uint16 _profitShareBps) {
        SCHOOL = _school;
        pillarName = _pillarName;
        focus = _focus;
        profitShareBps = _profitShareBps;
    }

    function recordImpact(address actor, string calldata role, uint256 value) external override onlyOracleOrSchool {
        // `value` represents the real-world impact measurement for this pillar.
        // We store it as:
        // - per-actor credits (used for transparency / potential future logic)
        // - pillar-wide `totalImpact` (used for reinvestment weighting)
        if (value == 0) revert();

        credits[actor] += value;
        totalImpact += value;
        emit ImpactRecorded(actor, role, value);

        // Relay the report to the school.
        //
        // Design note:
        // - This repo currently treats `value` as both the “impact/authenticity” input
        //   and the “revenue” parameter expected by `TheSchool.receivePillarReport`.
        // - `TheSchool` uses `_value` as contribution points and derives student scores.
        ISchoolIntegration(SCHOOL).receivePillarReport(address(this), actor, role, value, value);

    }


    function fund(uint256 amount) external override onlySchool {
        if (amount == 0) revert();
        totalRevenue += amount;
        emit PillarFunded(msg.sender, amount);
    }

    function setSchoolToken(address _token) external override onlySchool {
        if (_token == address(0)) revert();
        schoolToken = _token;
    }

    function setProfitShareBps(uint16 _profitShareBps) external override onlySchool {
        if (_profitShareBps > 10000) revert();
        profitShareBps = _profitShareBps;
        emit ProfitShareUpdated(_profitShareBps);
    }

    function setOracle(address oracle, bool allowed) external onlySchool {
        approvedOracles[oracle] = allowed;
        emit OracleUpdated(oracle, allowed);
    }

    function distributeProfit(uint256 amount) external override onlySchool {
        // Called by the school during “harvest” to move profit value into a
        // school-controlled sink.
        if (amount == 0 || schoolToken == address(0)) revert();
        uint256 balance = IERC20(schoolToken).balanceOf(address(this));
        if (balance < amount) revert();


        uint256 schoolShare = (amount * profitShareBps) / 10000;
        if (schoolShare > 0) {
            bool ok = IERC20(schoolToken).transfer(SCHOOL, schoolShare);
            require(ok, "profit transfer failed");
            emit ProfitReturned(schoolShare);
        }
    }

    function withdraw(address recipient, uint256 amount) external onlySchool {
        if (amount == 0 || schoolToken == address(0)) revert();
        uint256 balance = IERC20(schoolToken).balanceOf(address(this));
        if (balance < amount) revert();
        bool ok = IERC20(schoolToken).transfer(recipient, amount);
        require(ok, "withdraw failed");
        emit Withdrawal(recipient, amount);
    }
}
