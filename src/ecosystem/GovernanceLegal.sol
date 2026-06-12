// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract GovernanceLegal is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Governance & Legal", "Compliance, policy, security, diplomacy", 2500)
    {}
}
