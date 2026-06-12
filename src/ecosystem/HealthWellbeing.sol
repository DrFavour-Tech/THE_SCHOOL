// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract HealthWellbeing is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Health & Well-being", "Medical, pharmaceutical, wellness, sports", 2500)
    {}
}
