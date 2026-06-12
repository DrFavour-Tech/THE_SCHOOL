// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ISchoolIntegration} from "./ecosystem/ISchoolIntegration.sol";

contract SchoolToken is ERC20, Ownable {
    /// @notice Immutable reference to the core `TheSchool` contract.
    /// @dev The token notifies the school on each transfer so the school can
    ///      track burns / flows and keep its accounting auditable.
    address public immutable SCHOOL;

    // ---------------------------------------------------------------------
    // Tiered burn mechanics
    // ---------------------------------------------------------------------
    // The token is intentionally deflationary: certain transfers burn a
    // percentage of the amount and reduce total supply.
    //
    // Notes:
    // - `smallBurnBps` and `largeBurnBps` are basis points (1/10,000).
    // - Transfers >= `largeTransferThreshold` use the `largeBurnBps` rate.
    uint16 public smallBurnBps; // e.g. 100 = 1%
    uint16 public largeBurnBps; // e.g. 300 = 3%
    uint256 public largeTransferThreshold; // amount threshold for applying large burn


    uint256 public totalBurned;
    mapping(address => bool) public feeExempt;


    event BurnRatesUpdated(uint16 smallBurnBps, uint16 largeBurnBps, uint256 largeTransferThreshold);

    event FeeExemptUpdated(address indexed account, bool excluded);
    event TokenTransferNotified(address indexed from, address indexed to, uint256 amount, uint256 burned);

    function _transferInternal(address from, address to, uint256 amount) internal {
        _transfer(from, to, amount);
    }


    constructor(
        address _school,
        address[] memory recipients,
        uint256[] memory amounts,
        uint16 _smallBurnBps,
        uint16 _largeBurnBps,
        uint256 _largeTransferThreshold
    ) ERC20("The School Token", "SCHOOL") Ownable(_school) {


        require(_school != address(0), "invalid school address");
        require(recipients.length == amounts.length, "recipient length mismatch");
        require(_smallBurnBps <= 100, "small burn too high");
        require(_largeBurnBps <= 300, "large burn too high");

        SCHOOL = _school;


        // Tiered burn configuration (deployment-ready clarity)
        // burn bps are basis points (e.g. 100 = 1%).

        smallBurnBps = _smallBurnBps;
        largeBurnBps = _largeBurnBps;
        largeTransferThreshold = _largeTransferThreshold;

        feeExempt[_school] = true;
        feeExempt[address(this)] = true;


        for (uint256 i = 0; i < recipients.length; i++) {
            require(recipients[i] != address(0), "invalid recipient");
            _mint(recipients[i], amounts[i]);
        }
    }

    function setBurnRates(uint16 _smallBurnBps, uint16 _largeBurnBps, uint256 _largeTransferThreshold)
        external
        onlyOwner
    {
        require(_smallBurnBps <= 100, "small burn too high");
        require(_largeBurnBps <= 300, "large burn too high");
        smallBurnBps = _smallBurnBps;
        largeBurnBps = _largeBurnBps;
        largeTransferThreshold = _largeTransferThreshold;
        emit BurnRatesUpdated(_smallBurnBps, _largeBurnBps, _largeTransferThreshold);
    }


    function setFeeExempt(address account, bool excluded) external onlyOwner {
        feeExempt[account] = excluded;
        emit FeeExemptUpdated(account, excluded);
    }

    function mint(address recipient, uint256 amount) external onlyOwner {
        require(recipient != address(0), "invalid recipient");
        _mint(recipient, amount);
    }

    function _calcBurn(address from, address to, uint256 amount) internal view returns (uint256 burned) {
        // If either side is fee-exempt, do not burn.
        if (feeExempt[from] || feeExempt[to]) return 0;


        uint16 burnBps = amount >= largeTransferThreshold ? largeBurnBps : smallBurnBps;
        if (burnBps == 0) return 0;


        burned = (amount * uint256(burnBps)) / 10000;
    }

    function transfer(address to, uint256 amount) public override returns (bool) {
        // Compute burn first so we can adjust the amount that will be sent.
        // The school receives both the net amount and the burned amount via event.
        uint256 burned = _calcBurn(_msgSender(), to, amount);


        if (burned > 0) {
            _burn(_msgSender(), burned);
            totalBurned += burned;
            amount -= burned;
        }

        bool result = super.transfer(to, amount);

        if (SCHOOL != address(0)) {
            // Notify the school integration. This is *informational* for most
            // application logic; balance invariants are not enforced in the
            // school contract solely off this call.
            ISchoolIntegration(SCHOOL).receiveTokenFlow(address(this), _msgSender(), to, amount, burned);
        }


        emit TokenTransferNotified(_msgSender(), to, amount, burned);
        return result;
    }

    function transferFrom(address from, address to, uint256 amount) public override returns (bool) {
        uint256 burned = _calcBurn(from, to, amount);
        if (burned > 0) {
            _burn(from, burned);
            totalBurned += burned;
            amount -= burned;
        }

        uint256 totalAmount = amount + burned;
        _spendAllowance(from, _msgSender(), totalAmount);
        _transfer(from, to, amount);


        if (SCHOOL != address(0)) {
            ISchoolIntegration(SCHOOL).receiveTokenFlow(address(this), from, to, amount, burned);
        }

        emit TokenTransferNotified(from, to, amount, burned);
        return true;
    }
}
