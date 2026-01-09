FreightFi is a smart settlement layer for freight payment automation built on the Stacks blockchain using Clarity smart contracts. This system automates freight payments between shippers, carriers, and brokers with transparent, trustless settlement mechanisms.

## Overview

FreightFi enables:
- **Automated Payment Processing**: Smart contract-based payment settlements triggered by delivery confirmations
- **Escrow Management**: Secure fund holding until delivery conditions are met
- **Multi-Party Settlements**: Support for shippers, carriers, and freight brokers
- **Dispute Resolution**: Built-in dispute mechanism with timelock protections
- **Payment Milestones**: Support for partial payments based on delivery stages
- **Transparent Tracking**: Immutable record of all freight transactions

## Features

### Core Functionality
- Create freight shipment orders with automated payment terms
- Lock funds in escrow until delivery confirmation
- Multi-stage payment releases (pickup, in-transit, delivered)
- Dispute initiation and resolution workflows
- Cancellation handling with refund mechanisms
- Fee management for platform sustainability

### Payment Types
- **Full Payment on Delivery**: Single payment upon successful delivery
- **Milestone Payments**: Staged payments (e.g., 30% on pickup, 70% on delivery)
- **Broker Commissions**: Automatic commission splitting for freight brokers

### Security Features
- Timelock mechanisms for dispute windows
- Role-based access control (shipper, carrier, broker)
- Emergency pause functionality for contract owner
- Atomic payment settlements

## Smart Contract Architecture

### Main Contract: `freightfi.clar`

The contract manages the complete lifecycle of freight payments:

1. **Order Creation**: Shippers create shipment orders with payment details
2. **Fund Locking**: Payment amount locked in contract escrow
3. **Status Updates**: Carriers update shipment status (picked-up, in-transit, delivered)
4. **Payment Release**: Automated settlement upon delivery confirmation
5. **Dispute Handling**: Either party can initiate disputes within defined windows

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity
- **Testing Framework**: Clarinet
- **Contract Size**: 200+ lines
- **Data Structures**: Maps for shipments, payments, and user roles

## Project Structure

```
freightfi/
├── contracts/
│   └── freightfi.clar          # Main freight payment automation contract
├── tests/
│   └── freightfi.test.ts       # Contract test suite
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── docs/
│   ├── pr-title.txt
│   ├── pr-description.md
│   └── commit-message.txt
├── Clarinet.toml
├── package.json
└── README.md
```

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm

### Installation

```bash
cd freightfi
npm install
```

### Development

Check contract syntax:
```bash
clarinet check
```

Run tests:
```bash
clarinet test
```

### Usage Example

1. **Shipper creates a shipment order**:
   - Specifies carrier, amount, pickup/delivery locations
   - Funds are locked in escrow

2. **Carrier updates status**:
   - Confirms pickup
   - Updates to in-transit
   - Confirms delivery

3. **Automated settlement**:
   - Contract releases payment to carrier
   - Broker commission (if applicable) automatically distributed

4. **Dispute handling** (if needed):
   - Either party can initiate dispute within 72 hours
   - Resolution mechanism activates

## Contract Functions

### Public Functions

- `create-shipment`: Create new freight shipment order
- `confirm-pickup`: Carrier confirms cargo pickup
- `update-to-in-transit`: Update status to in-transit
- `confirm-delivery`: Carrier confirms successful delivery
- `release-payment`: Trigger payment release after delivery
- `initiate-dispute`: Either party can raise a dispute
- `resolve-dispute`: Admin/arbitrator resolves disputes
- `cancel-shipment`: Cancel before pickup with refund

### Read-Only Functions

- `get-shipment`: Retrieve shipment details
- `get-shipment-status`: Check current status
- `get-payment-info`: View payment details
- `calculate-broker-fee`: Calculate broker commission
- `is-dispute-window-open`: Check if dispute can be raised

## Use Cases

1. **Long-haul Trucking**: Automated payments for cross-country freight
2. **Last-mile Delivery**: Settlement for local delivery services
3. **Freight Brokerage**: Commission automation for freight brokers
4. **International Shipping**: Multi-party settlements with customs clearance milestones
5. **Contract Logistics**: Recurring shipment payment automation

## Security Considerations

- All payments are held in escrow until conditions are met
- Timelock mechanisms prevent premature withdrawals
- Dispute windows ensure fair resolution opportunities
- Role validation ensures only authorized parties can perform actions
- Emergency pause capability for critical situations

## Future Enhancements

- Integration with IoT sensors for automated status updates
- Oracle integration for real-world delivery verification
- Multi-currency support
- Insurance integration
- Reputation scoring for carriers and shippers

## License

MIT License

## Contact

For questions or support, please open an issue in the repository.

---

**Built with Clarity on Stacks blockchain**
