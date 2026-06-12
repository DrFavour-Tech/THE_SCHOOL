// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {TheSchool} from "../src/TheSchool.sol";
import {ResourceAcquisition} from "../src/ecosystem/ResourceAcquisition.sol";
import {PhysicalProduction} from "../src/ecosystem/PhysicalProduction.sol";
import {DigitalInfrastructure} from "../src/ecosystem/DigitalInfrastructure.sol";
import {HumanCapitalEdTech} from "../src/ecosystem/HumanCapitalEdTech.sol";
import {FinancialExchange} from "../src/ecosystem/FinancialExchange.sol";
import {LogisticsMobility} from "../src/ecosystem/LogisticsMobility.sol";
import {HealthWellbeing} from "../src/ecosystem/HealthWellbeing.sol";
import {CreativeIntellectual} from "../src/ecosystem/CreativeIntellectual.sol";
import {GovernanceLegal} from "../src/ecosystem/GovernanceLegal.sol";
import {CircularityWaste} from "../src/ecosystem/CircularityWaste.sol";
import {SchoolToken} from "../src/SchoolToken.sol";

contract DeployTheSchool is Script {
    /// @notice Foundry deployment script.
    /// @dev Environment variables:
    /// - `PRIVATE_KEY`: deployer private key
    /// The corresponding `script/deploy.sh` also requires `RPC_URL`.
    function run() external returns (TheSchool school, address[] memory pillarAddresses, SchoolToken token) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        require(deployerKey != 0, "PRIVATE_KEY env required");


        vm.startBroadcast(deployerKey);

        school = new TheSchool();
        console2.log("TheSchool deployed at", address(school));

        pillarAddresses = new address[](10);
        pillarAddresses[0] = address(new ResourceAcquisition(address(school)));
        pillarAddresses[1] = address(new PhysicalProduction(address(school)));
        pillarAddresses[2] = address(new DigitalInfrastructure(address(school)));
        pillarAddresses[3] = address(new HumanCapitalEdTech(address(school)));
        pillarAddresses[4] = address(new FinancialExchange(address(school)));
        pillarAddresses[5] = address(new LogisticsMobility(address(school)));
        pillarAddresses[6] = address(new HealthWellbeing(address(school)));
        pillarAddresses[7] = address(new CreativeIntellectual(address(school)));
        pillarAddresses[8] = address(new GovernanceLegal(address(school)));
        pillarAddresses[9] = address(new CircularityWaste(address(school)));

        for (uint256 i = 0; i < pillarAddresses.length; i++) {
            school.registerEcosystemPillar(pillarAddresses[i]);
            console2.log("Registered pillar", pillarAddresses[i]);
        }

        uint16 smallBurnBps = 100; // 1%
        uint16 largeBurnBps = 300; // 3%
        uint256 largeTransferThreshold = 10 ether;

        address[] memory recipients = new address[](11);
        uint256[] memory amounts = new uint256[](11);

        for (uint256 i = 0; i < pillarAddresses.length; i++) {
            recipients[i] = pillarAddresses[i];
            amounts[i] = 60_000 ether;
        }

        recipients[10] = address(school);
        amounts[10] = 400_000 ether;

        token = new SchoolToken(
            address(school),
            recipients,
            amounts,
            smallBurnBps,
            largeBurnBps,
            largeTransferThreshold
        );

        console2.log("SchoolToken deployed at", address(token));
        school.setSchoolToken(address(token));

        console2.log("Deployment complete.");
        vm.stopBroadcast();
    }
}
