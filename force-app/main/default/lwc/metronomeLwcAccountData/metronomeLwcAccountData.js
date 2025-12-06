import { LightningElement, track, wire, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import getMetronomeInvoices from '@salesforce/apex/MetronomeInvoiceController.getMetronomeInvoices';
import getCustomerBalances from '@salesforce/apex/MetronomeInvoiceController.getCustomerBalances';
import getContractSubscriptions from '@salesforce/apex/MetronomeInvoiceController.getContractSubscriptions';
import ACCOUNT_METRONOME_CUSTOMER_ID from '@salesforce/schema/Account.Metronome_Customer_ID__c';
import ACCOUNT_METRONOME_CONTRACT_ID from '@salesforce/schema/Account.Metronome_Contract_ID__c';
import getConfig from '@salesforce/apex/MetronomeConfigController.getConfig';

export default class MetronomeLwcAccountData extends LightningElement {
    @api recordId; // Account ID from the page context
    
    @track invoices = [];
    @track monthlyTotals = [];
    @track balances = [];
    @track subscriptions = [];
    @track isLoading = false;
    @track errorMessage = '';
    @track hasData = false;
    @track hasBalances = false;
    @track showNoDataMessage = true;
    @track showLineItemsModal = false;
    @track selectedInvoice = null;
    _metronomeConfigData = null;
    _metronomeConfigError = null;

    // Wire the Account record to get the Metronome Customer ID and Contract ID
    @wire(getRecord, { recordId: '$recordId', fields: [ACCOUNT_METRONOME_CUSTOMER_ID, ACCOUNT_METRONOME_CONTRACT_ID] })
    accountRecord;

    // Metronome configuration will be handled by wiredMetronomeConfig method

    // Getters for computed properties
    get accountMetronomeCustomerId() {
        return getFieldValue(this.accountRecord.data, ACCOUNT_METRONOME_CUSTOMER_ID);
    }

    get accountMetronomeContractId() {
        return getFieldValue(this.accountRecord.data, ACCOUNT_METRONOME_CONTRACT_ID);
    }

    get metronomeApiKey() {
        return this._metronomeConfigData?.apiToken;
    }

    get hasValidInputs() {
        return this.accountMetronomeCustomerId && this.metronomeApiKey;
    }

        get isButtonDisabled() {
            return this.isLoading;
        }

    get showNoCustomerIdMessage() {
        // Don't show customer ID message - if no customer ID, show empty component
        return false;
    }

    get showNoApiConfigMessage() {
        // Only show API config message if API key is missing AND we have a customer ID
        return !this.metronomeApiKey && this.accountMetronomeCustomerId;
    }

    get hasApiConfigError() {
        // Only show API config error if there's an error AND we have a customer ID
        return this._metronomeConfigError && this.accountMetronomeCustomerId;
    }

    get hasLineItems() {
        return this.selectedInvoice && this.selectedInvoice.line_items && this.selectedInvoice.line_items.length > 0;
    }

    get hasBalances() {
        return this.balances && this.balances.length > 0;
    }

    get hasSubscriptions() {
        return this.subscriptions && this.subscriptions.length > 0;
    }

    // Lifecycle hooks
    connectedCallback() {
        console.log('connectedCallback: Component connected', {
            recordId: this.recordId
        });
        // Load the Metronome configuration first
        this.loadMetronomeConfig();
        
        // Automatically load invoices, balances, and subscriptions when component loads if customer ID and API key are available
        // Use a timeout to ensure wired properties are ready
        setTimeout(() => {
            console.log('connectedCallback: Checking inputs after timeout', {
                customerId: this.accountMetronomeCustomerId,
                contractId: this.accountMetronomeContractId,
                apiKey: !!this.metronomeApiKey
            });
            if (this.accountMetronomeCustomerId && this.metronomeApiKey) {
                this.loadInvoices();
                this.loadBalances();
                // Only load subscriptions if contract ID is available
                if (this.accountMetronomeContractId) {
                    console.log('connectedCallback: Calling loadSubscriptions');
                    this.loadSubscriptions();
                } else {
                    console.log('connectedCallback: Skipping loadSubscriptions - no contract ID');
                }
            }
        }, 0);
    }

    // Load API configuration imperatively
    async loadMetronomeConfig() {
        try {
            const configData = await getConfig();
            this._metronomeConfigData = configData;
            this._metronomeConfigError = null;
            console.log('loadMetronomeConfig: Config loaded', {
                hasApiToken: !!configData.apiToken,
                customerId: this.accountMetronomeCustomerId,
                contractId: this.accountMetronomeContractId
            });
            // If API key becomes available and we have a customer ID, try to load invoices, balances, and subscriptions
            if (this.accountMetronomeCustomerId && configData.apiToken && !this.hasData && !this.isLoading) {
                this.loadInvoices();
                this.loadBalances();
                // Only load subscriptions if contract ID is available
                if (this.accountMetronomeContractId) {
                    console.log('loadMetronomeConfig: Calling loadSubscriptions');
                    this.loadSubscriptions();
                } else {
                    console.log('loadMetronomeConfig: Skipping loadSubscriptions - no contract ID');
                }
            }
        } catch (error) {
            this._metronomeConfigData = null;
            this._metronomeConfigError = error;
            this.errorMessage = 'Error loading Metronome configuration. Please check your API settings.';
        }
    }

    // Wired method to handle account record changes
    @wire(getRecord, { recordId: '$recordId', fields: [ACCOUNT_METRONOME_CUSTOMER_ID, ACCOUNT_METRONOME_CONTRACT_ID] })
    wiredAccountRecord(response) {
        console.log('wiredAccountRecord: Response received', {
            hasData: !!response.data,
            hasError: !!response.error,
            customerId: response.data ? getFieldValue(response.data, ACCOUNT_METRONOME_CUSTOMER_ID) : null,
            contractId: response.data ? getFieldValue(response.data, ACCOUNT_METRONOME_CONTRACT_ID) : null
        });
        
        if (response.data) {
            // Reload config when account changes to ensure we have the latest data
            this.loadMetronomeConfig();
            // If customer ID becomes available and we have an API key, try to load invoices, balances, and subscriptions
            if (this.accountMetronomeCustomerId && this.metronomeApiKey && !this.hasData && !this.isLoading) {
                this.loadInvoices();
                this.loadBalances();
                // Only load subscriptions if contract ID is available
                if (this.accountMetronomeContractId) {
                    console.log('wiredAccountRecord: Calling loadSubscriptions');
                    this.loadSubscriptions();
                } else {
                    console.log('wiredAccountRecord: Skipping loadSubscriptions - no contract ID');
                }
            }
        } else if (response.error) {
            console.error('wiredAccountRecord: Error loading account data', response.error);
            this.errorMessage = 'Error loading account data.';
        }
    }

    // Main method to load invoices
    async loadInvoices() {
        if (!this.hasValidInputs) {
            this.showToast('Error', 'Please ensure API configuration exists and Account has a Metronome Customer ID', 'error');
            return;
        }

        this.isLoading = true;
        this.errorMessage = '';
        this.clearData();

        try {
            const result = await getMetronomeInvoices({
                customerId: this.accountMetronomeCustomerId,
                apiKey: this.metronomeApiKey
            });


            if (result.success) {
                this.processInvoiceData(result.data);
                this.hasData = true;
                this.showNoDataMessage = false;
                this.showToast('Success', `Loaded ${this.invoices.length} invoices`, 'success');
                
                // Always render chart since both views are always shown
                Promise.resolve().then(() => {
                    this.renderChart();
                });
            } else {
                this.errorMessage = result.message || 'Failed to load invoices';
                this.showNoDataMessage = true;
            }
        } catch (error) {
            this.errorMessage = 'An unexpected error occurred while loading invoices: ' + error.message;
            this.showNoDataMessage = true;
        } finally {
            this.isLoading = false;
        }
    }

    // Process the invoice data for display
    processInvoiceData(invoices) {
        try {
            
            this.invoices = invoices.map(invoice => {
                return {
                    ...invoice,
                    shortId: invoice.id ? invoice.id.substring(0, 8) + '...' : 'N/A',
                    startDate: this.formatDate(invoice.start_timestamp),
                    endDate: this.formatDate(invoice.end_timestamp),
                    formattedAmount: this.formatAmount(invoice.total),
                    statusClass: this.getStatusClass(invoice.status),
                    lineItemsCount: invoice.line_items ? invoice.line_items.length : 0
                };
            });

            // Sort invoices by start date in descending order (most recent first)
            this.invoices.sort((a, b) => {
                const dateA = new Date(a.start_timestamp);
                const dateB = new Date(b.start_timestamp);
                return dateB - dateA; // Descending order (newest first)
            });


            // Process monthly totals for the graph
            this.processMonthlyTotals();
        } catch (error) {
            throw error;
        }
    }

    // Process monthly totals for the last 12 months
    processMonthlyTotals() {
        const monthlyData = new Map();
        const now = new Date();
        
        // Initialize last 12 months with zero values
        for (let i = 11; i >= 0; i--) {
            const date = new Date(now.getFullYear(), now.getMonth() - i, 1);
            const monthKey = date.toISOString().substring(0, 7); // YYYY-MM format
            monthlyData.set(monthKey, {
                month: date.toLocaleDateString('en-US', { month: 'short', year: 'numeric' }),
                total: 0
            });
        }

        // Aggregate invoice totals by month
        this.invoices.forEach(invoice => {
            const invoiceDate = new Date(invoice.start_timestamp);
            const monthKey = invoiceDate.toISOString().substring(0, 7);
            
            if (monthlyData.has(monthKey)) {
                monthlyData.get(monthKey).total += invoice.total;
            }
        });

        this.monthlyTotals = Array.from(monthlyData.values());
    }

    // Render the chart using a simple HTML/CSS bar chart
    renderChart() {
        const canvas = this.template.querySelector('[data-chart="monthly-totals"]');
        if (!canvas || this.monthlyTotals.length === 0) {
            return;
        }

        // Create a simple HTML bar chart instead of using Chart.js
        this.renderSimpleBarChart(canvas);
    }

    // Render a simple bar chart using HTML/CSS
    renderSimpleBarChart(container) {
        if (!container) return;

        // Clear existing content
        container.innerHTML = '';

        // Find max value for scaling (excluding zero values for better scaling)
        const nonZeroValues = this.monthlyTotals.map(item => item.total / 100).filter(val => val > 0);
        const maxValue = nonZeroValues.length > 0 ? Math.max(...nonZeroValues) : 1;
        
        // Create chart HTML with fixed height container
        let chartHTML = '<div class="simple-chart" style="height: 300px;">';
        
        this.monthlyTotals.forEach(item => {
            const amount = item.total / 100;
            const isZero = amount === 0;
            
            // Calculate heights using pixel values instead of percentages
            let heightPx;
            if (isZero) {
                heightPx = 20; // Fixed 20px height for zero values
            } else {
                // Scale the non-zero value to use most of the available height (300px max)
                heightPx = Math.max((amount / maxValue) * 300, 30); // Use 300px max, minimum 30px
            }
            
            
            const formattedAmount = amount.toFixed(2);
            
            chartHTML += `
                <div class="chart-bar-container">
                    <div class="chart-bar ${isZero ? 'zero-value' : ''}" style="height: ${heightPx}px;" title="$${formattedAmount}">
                    </div>
                    <div class="chart-label">${item.month}</div>
                </div>
            `;
        });
        
        chartHTML += '</div>';
        container.innerHTML = chartHTML;
    }

    // Utility methods
    formatDate(timestamp) {
        if (!timestamp) return '';
        const date = new Date(timestamp);
        return date.toLocaleDateString('en-US', {
            year: 'numeric',
            month: 'short',
            day: 'numeric',
            timeZone: 'UTC'
        });
    }

    formatAmount(amountInCents) {
        if (amountInCents === null || amountInCents === undefined) return '$0.00';
        return '$' + (amountInCents / 100).toFixed(2);
    }

    formatBalanceAmount(amountInCents, currencyName) {
        if (amountInCents === null || amountInCents === undefined) {
            if (currencyName === 'USD (cents)') {
                return '$0.00';
            } else {
                return currencyName ? `0 ${currencyName}` : '0';
            }
        }
        
        // If currency is USD (cents), divide by 100 and show with $ sign
        if (currencyName === 'USD (cents)') {
            return '$' + (amountInCents / 100).toFixed(2);
        } else {
            // Otherwise, show the amount with the currency name
            return `${amountInCents} ${currencyName || ''}`;
        }
    }

    getStatusClass(status) {
        switch (status?.toUpperCase()) {
            case 'FINALIZED':
                return 'slds-badge slds-badge_success';
            case 'PENDING':
                return 'slds-badge slds-badge_warning';
            case 'DRAFT':
                return 'slds-badge slds-badge_inverse';
            default:
                return 'slds-badge slds-badge_lightest';
        }
    }

    clearData() {
        this.invoices = [];
        this.monthlyTotals = [];
        this.balances = [];
        this.subscriptions = [];
        this.hasData = false;
        this.hasBalances = false;
        this.showNoDataMessage = true;
        this.errorMessage = '';
        
        if (this.chartInstance) {
            this.chartInstance.destroy();
            this.chartInstance = null;
        }
    }

    showToast(title, message, variant) {
        const event = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
        });
        this.dispatchEvent(event);
    }

    // Load customer balances
    async loadBalances() {
        if (!this.hasValidInputs) {
            return;
        }

        try {
            const result = await getCustomerBalances({
                customerId: this.accountMetronomeCustomerId,
                contractId: null, // Can be made configurable if needed
                apiKey: this.metronomeApiKey
            });


            if (result.success) {
                this.processBalanceData(result.data);
                this.hasBalances = true;
            } else {
                // Don't show error for balances, just log it
            }
        } catch (error) {
            // Don't show error for balances, just log it
        }
    }

    // Process balance data for display
    processBalanceData(balances) {
        const commitProductId = '83a0c7eb-a9e5-4ff9-9090-395af2e552f2';
        
        // Filter out balances related to the commit product ID
        const filteredBalances = balances.filter(balance => {
            // Filter out commit product balances
            if (balance.product && balance.product.id === commitProductId) {
                return false;
            }
            
            return true;
        });
        
        this.balances = filteredBalances.map(balance => {
            // Recalculate percentage to ensure accuracy
            let percentageUsed = 0;
            if (balance.totalAmount && balance.totalAmount > 0) {
                percentageUsed = (balance.usedAmount / balance.totalAmount) * 100;
                // Cap at 100%
                if (percentageUsed > 100) {
                    percentageUsed = 100;
                }
            }
            
            // Ensure percentage is a number, not a string
            percentageUsed = Number(percentageUsed);
            
            const progressBarStyle = `width: ${Math.min(percentageUsed, 100)}%`;
            
            // Format dates
            const formattedStartDate = balance.startDate ? this.formatDate(balance.startDate) : 'N/A';
            const formattedEndDate = balance.endDate ? this.formatDate(balance.endDate) : 'N/A';
            
            // Get currency name from balance
            const currencyName = balance.currencyName || 'USD (cents)'; // Default to USD (cents) if not provided
            
            // Format amounts based on currency
            // totalAmount and usedAmount are in cents (or base units for other currencies)
            // remainingAmount is already divided by 100 in Apex (in USD), so for USD we use it directly, for others we need to convert back
            let formattedTotalAmount, formattedUsedAmount, formattedRemainingAmount;
            
            if (currencyName === 'USD (cents)') {
                // USD (cents): divide by 100 and show with $ sign
                formattedTotalAmount = this.formatBalanceAmount(balance.totalAmount, currencyName);
                formattedUsedAmount = this.formatBalanceAmount(balance.usedAmount, currencyName);
                // remainingAmount is already in USD (divided by 100), so format as USD
                formattedRemainingAmount = '$' + (balance.remainingAmount || 0).toFixed(2);
            } else {
                // Other currencies: show amount with currency name
                formattedTotalAmount = this.formatBalanceAmount(balance.totalAmount, currencyName);
                formattedUsedAmount = this.formatBalanceAmount(balance.usedAmount, currencyName);
                // remainingAmount is in USD (divided by 100), but for other currencies we need to show it with the currency name
                // Since remainingAmount was divided by 100, we multiply by 100 to get back to base units
                const remainingInBaseUnits = (balance.remainingAmount || 0) * 100;
                formattedRemainingAmount = this.formatBalanceAmount(remainingInBaseUnits, currencyName);
            }
            
            return {
                ...balance,
                formattedTotalAmount: formattedTotalAmount,
                formattedUsedAmount: formattedUsedAmount,
                formattedRemainingAmount: formattedRemainingAmount,
                percentageUsed: percentageUsed.toFixed(1),
                percentageUsedValue: percentageUsed, // Numeric value for aria-valuenow
                progressBarStyle: progressBarStyle,
                formattedStartDate: formattedStartDate,
                formattedEndDate: formattedEndDate
            };
        });
    }

    // Handle refresh button click
    handleRefresh() {
        console.log('handleRefresh: Refresh button clicked');
        this.loadInvoices();
        this.loadBalances();
        // Only load subscriptions if contract ID is available
        if (this.accountMetronomeContractId) {
            console.log('handleRefresh: Calling loadSubscriptions');
            this.loadSubscriptions();
        } else {
            console.log('handleRefresh: Skipping loadSubscriptions - no contract ID');
        }
    }

    // Load contract subscriptions
    async loadSubscriptions() {
        if (!this.hasValidInputs || !this.accountMetronomeContractId) {
            console.log('loadSubscriptions: Missing required inputs', {
                hasValidInputs: this.hasValidInputs,
                customerId: this.accountMetronomeCustomerId,
                contractId: this.accountMetronomeContractId,
                apiKey: !!this.metronomeApiKey
            });
            return;
        }

        try {
            console.log('loadSubscriptions: Calling API', {
                customerId: this.accountMetronomeCustomerId,
                contractId: this.accountMetronomeContractId
            });
            
            const result = await getContractSubscriptions({
                customerId: this.accountMetronomeCustomerId,
                contractId: this.accountMetronomeContractId,
                apiKey: this.metronomeApiKey
            });

            console.log('loadSubscriptions: API result', result);

            if (result.success) {
                this.subscriptions = result.subscriptions || [];
                console.log('loadSubscriptions: Subscriptions loaded', this.subscriptions.length, this.subscriptions);
            } else {
                console.error('loadSubscriptions: API call failed', result.message);
                this.subscriptions = [];
            }
        } catch (error) {
            console.error('loadSubscriptions: Error occurred', error);
            this.subscriptions = [];
        }
    }

    // Modal handlers
    handleRowClick(event) {
        const invoiceId = event.currentTarget.dataset.invoiceId;
        const invoice = this.invoices.find(inv => inv.id === invoiceId);
        
        if (invoice) {
            // Format line items for display (divide by 100 to convert from cents to USD)
            const formattedInvoice = {
                ...invoice,
                line_items: invoice.line_items ? invoice.line_items.map(item => ({
                    ...item,
                    formattedUnitPrice: item.unit_price ? this.formatAmount(item.unit_price) : '$0.00',
                    formattedTotal: item.total ? this.formatAmount(item.total) : '$0.00'
                })) : []
            };
            
            this.selectedInvoice = formattedInvoice;
            this.showLineItemsModal = true;
        }
    }

    closeLineItemsModal() {
        this.showLineItemsModal = false;
        this.selectedInvoice = null;
    }

    // Cleanup when component is destroyed
    disconnectedCallback() {
        if (this.chartInstance) {
            this.chartInstance.destroy();
        }
    }
}
