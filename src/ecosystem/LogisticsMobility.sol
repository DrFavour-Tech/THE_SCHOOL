// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract LogisticsMobility is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Logistics & Mobility", "Transport, supply chain, delivery, shipping", 2500)
    {}
}
