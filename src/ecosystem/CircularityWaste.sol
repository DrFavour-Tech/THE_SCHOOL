// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract CircularityWaste is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Circularity & Waste", "Recycling, repair, energy recovery, ecology", 2500)
    {}
}
