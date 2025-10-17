# ENS-like Name Service Smart Contract

A decentralized naming service for the Stacks blockchain, providing human-readable names for blockchain addresses similar to Ethereum Name Service (ENS).

## Overview

This smart contract implements a comprehensive domain name system on the Stacks blockchain, allowing users to register, manage, and resolve human-readable names to blockchain addresses. The system includes support for subdomains, text records, reverse resolution, and expiration management.

## Features

- **Name Registration**: Register unique names with customizable duration
- **Name Renewal**: Extend registration periods for existing names
- **Name Transfer**: Transfer ownership of registered names
- **Name Resolution**: Map names to Stacks addresses
- **Reverse Resolution**: Map addresses back to primary names
- **Text Records**: Store arbitrary key-value data associated with names
- **Subdomain Support**: Create and manage subdomains under owned names
- **Grace Period**: 36-day grace period after expiration for renewal
- **Premium Names**: Special pricing for short or premium names
- **Treasury Management**: Centralized fee collection

## Constants

### Name Length Constraints
- Minimum name length: 3 characters
- Maximum name length: 64 characters

### Time Periods
- Registration period: 52,560 blocks (approximately 1 year)
- Grace period: 5,256 blocks (approximately 36 days)
- Minimum registration: 144 blocks (approximately 1 day)

### Pricing
- Base price: 1,000,000 microSTX (1 STX) for standard names
- Premium price: 10,000,000 microSTX (10 STX) for premium/short names (less than 5 characters)
- Price multiplier: Adjustable by contract owner (default 100%)

## Data Structures

### Name Registry
Stores core information about registered names:
- Owner principal
- Registration timestamp
- Expiration timestamp
- Resolver principal

### Name Resolution
Maps names to Stacks addresses for forward resolution.

### Reverse Resolution
Maps Stacks addresses to their primary name.

### Subdomain Registry
Tracks subdomains under parent domains with ownership information.

### Text Records
Stores key-value pairs associated with names (max 256 UTF-8 characters per value).

### Premium Names
Flags specific names as premium for special pricing.

## Read-Only Functions

### is-valid-name
```clarity
(is-valid-name (name (string-ascii 64)))
```
Validates name length constraints.

### is-valid-principal
```clarity
(is-valid-principal (principal-to-check principal))
```
Ensures a principal is not the contract itself.

### get-name-info
```clarity
(get-name-info (name (string-ascii 64)))
```
Returns complete registration information for a name.

### is-name-available
```clarity
(is-name-available (name (string-ascii 64)))
```
Checks if a name is available for registration (unregistered or past grace period).

### is-in-grace-period
```clarity
(is-in-grace-period (name (string-ascii 64)))
```
Determines if a name is expired but still within the grace period.

### resolve-name
```clarity
(resolve-name (name (string-ascii 64)))
```
Returns the address associated with a name.

### reverse-resolve
```clarity
(reverse-resolve (address principal))
```
Returns the primary name associated with an address.

### get-text-record
```clarity
(get-text-record (name (string-ascii 64)) (key (string-ascii 32)))
```
Retrieves a text record value for a given name and key.

### get-name-owner
```clarity
(get-name-owner (name (string-ascii 64)))
```
Returns the owner of a registered name.

### get-registration-price
```clarity
(get-registration-price (name (string-ascii 64)) (duration uint))
```
Calculates the registration cost based on name and duration.

### is-name-owner
```clarity
(is-name-owner (name (string-ascii 64)) (account principal))
```
Verifies if an account owns a specific unexpired name.

## Public Functions

### register-name
```clarity
(register-name (name (string-ascii 64)) (duration uint))
```
Registers a new name for the specified duration. Requires payment of registration fee.

**Requirements:**
- Name must be valid (3-64 characters)
- Duration must meet minimum registration blocks
- Name must be available
- Sufficient STX payment

### renew-name
```clarity
(renew-name (name (string-ascii 64)) (duration uint))
```
Extends the registration period of an owned name.

**Requirements:**
- Caller must be the name owner
- Valid duration and payment
- Name must exist

### transfer-name
```clarity
(transfer-name (name (string-ascii 64)) (new-owner principal))
```
Transfers name ownership to a new principal.

**Requirements:**
- Caller must be current owner
- Name must not be expired
- New owner must be a valid principal

### set-resolution
```clarity
(set-resolution (name (string-ascii 64)) (address principal))
```
Sets the address that a name resolves to.

**Requirements:**
- Caller must be name owner
- Name must not be expired

### set-primary-name
```clarity
(set-primary-name (name (string-ascii 64)))
```
Sets a name as the primary name for reverse resolution.

**Requirements:**
- Name must resolve to caller's address
- Name must not be expired

### set-text-record
```clarity
(set-text-record (name (string-ascii 64)) (key (string-ascii 32)) (value (string-utf8 256)))
```
Associates a key-value text record with a name.

**Requirements:**
- Caller must be name owner
- Name must not be expired
- Key and value must be non-empty

### register-subdomain
```clarity
(register-subdomain (parent (string-ascii 64)) (subdomain (string-ascii 64)) (owner principal))
```
Creates a subdomain under an owned parent domain.

**Requirements:**
- Caller must own parent domain
- Parent domain must not be expired
- Subdomain must not already exist

### transfer-subdomain
```clarity
(transfer-subdomain (parent (string-ascii 64)) (subdomain (string-ascii 64)) (new-owner principal))
```
Transfers subdomain ownership.

**Requirements:**
- Caller must own the subdomain
- New owner must be valid

## Admin Functions

### set-premium-name
```clarity
(set-premium-name (name (string-ascii 64)) (is-premium bool))
```
Designates a name as premium (contract owner only).

### set-treasury
```clarity
(set-treasury (new-treasury principal))
```
Updates the treasury address for fee collection (contract owner only).

### set-price-multiplier
```clarity
(set-price-multiplier (new-multiplier uint))
```
Adjusts the global price multiplier (contract owner only).

### withdraw-stx
```clarity
(withdraw-stx (amount uint) (recipient principal))
```
Emergency withdrawal function for contract owner.

## Error Codes

- `u100`: Owner-only function
- `u101`: Name not found
- `u102`: Name already registered
- `u103`: Unauthorized action
- `u104`: Name expired
- `u105`: Invalid name format
- `u106`: Insufficient payment
- `u107`: Name too short
- `u108`: Name too long
- `u109`: Name in grace period
- `u110`: Transfer failed
- `u111`: Invalid principal
- `u112`: Invalid amount