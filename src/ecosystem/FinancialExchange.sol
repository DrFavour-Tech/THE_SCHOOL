// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract FinancialExchange is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Financial Exchange", "Banking, insurance, investment, payments", 2500)
    {}
}
