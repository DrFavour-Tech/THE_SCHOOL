// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract PhysicalProduction is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Physical Production", "Manufacturing, heavy industry, construction", 2500)
    {}
}
