// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

interface IEcosystemPillar {
    function pillarName() external view returns (string memory);
    function focus() external view returns (string memory);
    function school() external view returns (address);
    function totalImpact() external view returns (uint256);
    function totalRevenue() external view returns (uint256);
    function profitShareBps() external view returns (uint16);
    function recordImpact(address actor, string calldata role, uint256 value) external;
    function fund(uint256 amount) external;
    function setSchoolToken(address token) external;
    function setProfitShareBps(uint16 _profitShareBps) external;
    function distributeProfit(uint256 amount) external;
}
