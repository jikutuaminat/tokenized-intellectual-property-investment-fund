# Tokenized Intellectual Property Investment Fund

A decentralized platform for tokenizing intellectual property assets and enabling fractional investment through Clarity smart contracts on the Stacks blockchain.

## Overview

This repository contains two Clarity smart contracts that create a comprehensive IP investment ecosystem:

- ip-fund-token: Tokenizes IP assets into fractional ownership tokens with governance and trading capabilities
- revenue-distributor: Manages revenue distribution from IP monetization to token holders

## Features

- **IP Tokenization**: Convert patents, copyrights, and trademarks into tradeable tokens
- **Fractional Ownership**: Enable multiple investors to own portions of valuable IP assets
- **Revenue Distribution**: Automatic distribution of licensing and royalty income
- **Governance Rights**: Token holders participate in IP management decisions
- **Transparent Valuation**: On-chain tracking of IP asset performance and returns

## Project Structure

- contracts/
  - ip-fund-token.clar
  - revenue-distributor.clar
- settings/
  - Devnet.toml, Testnet.toml, Mainnet.toml
- Clarinet.toml, package.json, vitest.config.js, tsconfig.json

## Development

1. Install prerequisites:
   - Node.js LTS
   - Clarinet (via npm or binary)
   - Git and GitHub CLI

2. Set up the workspace:
   ```bash
   echo "y" | clarinet new tokenized-intellectual-property-investment-fund
   ```

3. Create contracts:
   ```bash
   clarinet contract new ip-fund-token
   clarinet contract new revenue-distributor
   ```

4. Check syntax:
   ```bash
   clarinet check
   ```

## Contracts

### ip-fund-token
- Register and tokenize IP assets (patents, copyrights, trademarks)
- Issue fractionalized tokens representing ownership stakes
- Manage token transfers and trading
- Implement governance voting for IP decisions
- Track IP asset metadata and valuation

### revenue-distributor
- Collect revenue from IP licensing and royalties
- Calculate proportional distributions to token holders
- Handle automated distribution events
- Manage distribution schedules and claims
- Provide revenue reporting and analytics

## Use Cases

- **IP Owners**: Monetize IP assets through tokenization and fundraising
- **Investors**: Access fractional ownership of valuable IP portfolios
- **Fund Managers**: Create and manage diversified IP investment funds
- **Licensees**: Transparent licensing and royalty payment systems

## Testing

- Use `clarinet check` for static analysis
- Add comprehensive tests under `tests/` using vitest
- Test tokenization, trading, and revenue distribution workflows

## Security Notes

- No cross-contract calls or traits used by design for maximum simplicity
- All IP and financial data stored on-chain for transparency
- Multi-signature governance for critical fund decisions
- Regular audits recommended for production deployment

## License

MIT
