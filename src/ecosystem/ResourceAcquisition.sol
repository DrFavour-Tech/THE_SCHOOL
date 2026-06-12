// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract ResourceAcquisition is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Resource Acquisition", "Mining, farming, forestry, water, energy", 2500)
    {}
}
