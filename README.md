# Metronome Pricing & Contract - Salesforce Integration

Salesforce Lightning Web Component (LWC) application for managing Metronome pricing, contracts, and billing data.

## Summary

This app integrates Metronome billing data into Salesforce, providing:
- **Pricing Management**: View and sync Metronome rate card with Salesforce price book
- **Account Data**: Display Metronome invoices, balances, and subscriptions on Account records
- **Opportunity Integration**: Create a Metronome contract when an opportunity is closed won with overrides, subscriptions and commits

## Architecture

- **Lightning Web Components (LWC)**: Frontend UI components
  - `metronomePricing`: Pricing and rate card management
  - `metronomeLwcAccountData`: Account billing data display
  - `metronomeApiConfig`: API configuration management

- **Apex Controllers**: Server-side logic
  - `MetronomeApiController`: Metronome API integration and price book sync
  - `MetronomeInvoiceController`: Invoice and balance data retrieval
  - `MetronomeConfigController`: Configuration management

- **Security**: All API calls are made server-side through Apex to comply with Salesforce's Content Security Policy

## Deployment

1. **Authorize your org**:
   ```bash
   sf project deploy start --target-org manu@metronome.com
   ```

2. **Deploy all metadata**:
   ```bash
   sf project deploy start --target-org manu@metronome.com
   ```

The deployment includes:
- Apex classes and triggers
- Lightning Web Components
- Custom objects and fields
- Remote site settings

## Configuration

Configure Metronome API settings via the `Metronome_Config__c` custom object:
- API Token
- Commit Product ID
