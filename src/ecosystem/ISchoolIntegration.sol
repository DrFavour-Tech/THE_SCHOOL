// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

interface ISchoolIntegration {
    function receivePillarReport(address pillar, address actor, string calldata role, uint256 value, uint256 revenue)
        external;

    function receiveTokenFlow(address token, address from, address to, uint256 amount, uint256 burned) external;
}
