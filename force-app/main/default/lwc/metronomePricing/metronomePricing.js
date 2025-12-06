import { LightningElement, track } from 'lwc';
import fetchMetronomeRates from '@salesforce/apex/MetronomeApiController.fetchMetronomeRates';
import fetchMetronomeRateCards from '@salesforce/apex/MetronomeApiController.fetchMetronomeRateCards';
import createPriceBookFromMetronomeRates from '@salesforce/apex/MetronomeApiController.createPriceBookFromMetronomeRates';
import refreshPriceBookFromMetronomeRates from '@salesforce/apex/MetronomeApiController.refreshPriceBookFromMetronomeRates';
import checkExistingPriceBook from '@salesforce/apex/MetronomeApiController.checkExistingPriceBook';
import getPriceBookEntries from '@salesforce/apex/MetronomeApiController.getPriceBookEntries';
import deletePriceBookAndRelatedRecords from '@salesforce/apex/MetronomeApiController.deletePriceBookAndRelatedRecords';
import getConfig from '@salesforce/apex/MetronomeConfigController.getConfig';

export default class MetronomePricing extends LightningElement {

    @track rates = [];
    @track rateCards = [];
    @track selectedRateCardId = '';
    @track isLoading = false;
    @track isLoadingRateCards = false;
    @track isCreatingPriceBook = false;
    @track isSyncingPriceBook = false;
    @track isDeletingPriceBook = false;
    @track error = null;
    @track successMessage = null;
    @track existingPriceBook = null;
    @track hasExistingPriceBook = false;
    @track isLoadingExistingPriceBook = false;
    @track priceBookEntriesMap = new Map();
    @track showApiConfig = false;
    @track showApiConfigRequired = false;

    connectedCallback() {
        this.loadRateCards();
    }

    get rateCardOptions() {
        return this.rateCards.map(card => ({
            label: card.name,
            value: card.id
        }));
    }

    get isButtonDisabled() {
        return this.isCreatingPriceBook || this.isSyncingPriceBook;
    }

    async loadRateCards() {
        this.isLoadingRateCards = true;
        this.error = null;
        this.showApiConfigRequired = false;

        try {
            // First, check if API config exists
            const config = await getConfig();
            if (!config || !config.apiToken) {
                this.showApiConfigRequired = true;
                this.isLoadingRateCards = false;
                return; // Stop here if API is not configured
            }

            // If API is configured, proceed with loading rate cards
            const result = await fetchMetronomeRateCards();
            this.rateCards = result.data || [];
            if (this.rateCards.length > 0) {
                this.selectedRateCardId = this.rateCards[0].id;
                this.loadRates();
            }
        } catch (error) {
            console.error('Error loading rate cards:', error);
            // Check for specific error messages indicating missing config
            if (error.body && error.body.message && 
                (error.body.message.includes('API configuration not found') || 
                 error.body.message.includes('API Token is not configured'))) {
                this.showApiConfigRequired = true;
            } else {
                this.error = 'Failed to load rate cards: ' + (error.body && error.body.message ? error.body.message : error.message);
            }
        } finally {
            this.isLoadingRateCards = false;
        }
    }

    loadRates() {
        if (!this.selectedRateCardId) {
            return;
        }

        this.isLoading = true;
        this.error = null;
        this.successMessage = null; // Clear messages on new load

        // Call Apex method with selected rate card ID
        fetchMetronomeRates({ rateCardId: this.selectedRateCardId, at: null })
            .then(result => {
                this.rates = result.rates || [];
                this.greeting = 'Metronome Pricing Dashboard';
                
                // First load price book entries, then check existing price book
                // This ensures sync status is calculated after price book entries are loaded
                this.loadPriceBookEntries()
                    .then(() => {
                        this.checkExistingPriceBook();
                    })
                    .catch(error => {
                        console.error('Error in price book operations:', error);
                        this.checkExistingPriceBook();
                    });
            })
            .catch(error => {
                this.error = 'Failed to load rates: ' + error.body.message;
                console.error('Error loading rates:', error);
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleRateCardChange(event) {
        this.selectedRateCardId = event.detail.value;
        // Clear existing price book entries and sync status when rate card changes
        this.priceBookEntriesMap = new Map();
        this.hasExistingPriceBook = false;
        this.existingPriceBook = null;
        this.rates = []; // Clear rates to force fresh load
        this.error = null;
        this.successMessage = null;
        this.loadRates();
    }

    loadPriceBookEntries() {
        if (!this.selectedRateCardId) {
            return Promise.resolve();
        }

        console.log('Loading price book entries for rate card:', this.selectedRateCardId);
        return getPriceBookEntries({ rateCardId: this.selectedRateCardId })
            .then(result => {
                console.log('Raw price book entries result:', result);
                // Create a map for quick lookup
                this.priceBookEntriesMap = new Map();
                if (result && result.length > 0) {
                    result.forEach(entry => {
                        console.log('Adding price book entry:', entry.productCode, '->', entry.unitPrice);
                        this.priceBookEntriesMap.set(entry.productCode, entry.unitPrice);
                    });
                }
                
                // Update sync status for all rates
                this.updateSyncStatus();
                console.log('Price book entries loaded:', this.priceBookEntriesMap.size, 'entries');
                console.log('Price book entries map:', Array.from(this.priceBookEntriesMap.entries()));
            })
            .catch(error => {
                console.error('Error loading price book entries:', error);
                this.priceBookEntriesMap = new Map();
                // Still update sync status even if price book entries fail to load
                this.updateSyncStatus();
            });
    }

    updateSyncStatus() {
        if (!this.rates || this.rates.length === 0) {
            console.log('No rates to update sync status for');
            return;
        }

        console.log('Updating sync status for', this.rates.length, 'rates');
        console.log('Price book entries available:', this.priceBookEntriesMap.size);

        this.rates.forEach((rate, index) => {
            // Always reset sync status properties to ensure fresh calculation
            rate.isInSync = false;
            rate.syncTooltip = 'Loading...';

            if (rate.rate && rate.rate.price !== null && rate.rate.price !== undefined) {
                // Convert Metronome price if needed (USD cents)
                let metronomePrice = rate.rate.price;
                if (rate.rate.credit_type && rate.rate.credit_type.name && 
                    rate.rate.credit_type.name.includes('USD') && rate.rate.credit_type.name.includes('cents')) {
                    metronomePrice = metronomePrice / 100;
                }

                // Generate the same product identifier used in creation
                let productIdentifier = rate.product_id;
                if (rate.billing_frequency) {
                    productIdentifier += '_' + rate.billing_frequency;
                }
                if (rate.pricing_group_values && Object.keys(rate.pricing_group_values).length > 0) {
                    // Create a hash of the pricing group values with sorted keys to match Apex behavior
                    const sortedKeys = Object.keys(rate.pricing_group_values).sort();
                    const sortedObject = {};
                    sortedKeys.forEach(key => {
                        sortedObject[key] = rate.pricing_group_values[key];
                    });
                    // Normalize JSON: remove whitespace to match Apex JSON.serialize() behavior
                    const jsonString = JSON.stringify(sortedObject).replace(/\s+/g, '');
                    const keysHash = this.hashCode(jsonString);
                    productIdentifier += '_' + keysHash;
                    // Debug: log the JSON string and hash for troubleshooting
                    console.log('Product ID:', rate.product_id, '| JSON:', jsonString, '| Hash:', keysHash, '| Full ID:', productIdentifier);
                }

                // Get the price from Salesforce
                const salesforcePrice = this.priceBookEntriesMap.get(productIdentifier);
                
                if (salesforcePrice !== undefined) {
                    // Compare prices (allow for very small floating point differences only)
                    const priceDifference = Math.abs(salesforcePrice - metronomePrice);
                    rate.isInSync = priceDifference < 0.0001; // 0.01 cent tolerance
                    
                    // Add debug info to tooltip
                    rate.syncTooltip = `Metronome: $${metronomePrice.toFixed(2)} | Salesforce: $${salesforcePrice.toFixed(2)} | Diff: $${priceDifference.toFixed(4)} | ${rate.isInSync ? 'IN SYNC' : 'NOT IN SYNC'}`;
                } else {
                    rate.isInSync = false;
                    // Enhanced debug: show all available product codes for comparison
                    const availableCodes = Array.from(this.priceBookEntriesMap.keys()).filter(code => 
                        code.startsWith(rate.product_id + (rate.billing_frequency ? '_' + rate.billing_frequency : ''))
                    );
                    rate.syncTooltip = `Metronome: $${metronomePrice.toFixed(2)} | Salesforce: NOT FOUND | Generated ID: ${productIdentifier} | Available IDs: ${availableCodes.slice(0, 3).join(', ')}${availableCodes.length > 3 ? '...' : ''}`;
                    console.log('Product not found. Generated:', productIdentifier, '| Available codes:', availableCodes);
                }
            } else {
                rate.isInSync = false;
                rate.syncTooltip = 'No price data available';
            }
        });
    }

    hashCode(str) {
        // Implement Java's String hashCode() method: s[0]*31^(n-1) + s[1]*31^(n-2) + ... + s[n-1]
        let hash = 0;
        for (let i = 0; i < str.length; i++) {
            hash = (hash * 31 + str.charCodeAt(i)) | 0; // | 0 converts to 32-bit signed integer
        }
        return hash.toString();
    }

    checkExistingPriceBook() {
        if (!this.selectedRateCardId) {
            return;
        }

        this.isLoadingExistingPriceBook = true;

        checkExistingPriceBook({ rateCardId: this.selectedRateCardId })
            .then(result => {
                this.hasExistingPriceBook = result.hasExistingPriceBook;
                this.existingPriceBook = result.existingPriceBook || null;
                console.log('Existing price book check result:', result);
            })
            .catch(error => {
                console.error('Error checking existing price book:', error);
                this.hasExistingPriceBook = false;
                this.existingPriceBook = null;
            })
            .finally(() => {
                this.isLoadingExistingPriceBook = false;
            });
    }

    handleCreatePriceBook() {
        if (!this.selectedRateCardId) {
            this.error = 'Please select a rate card first';
            return;
        }

        this.isCreatingPriceBook = true;
        this.error = null;
        this.successMessage = null;

        createPriceBookFromMetronomeRates({ rateCardId: this.selectedRateCardId })
            .then(result => {
                this.successMessage = result;
                console.log('Price book created successfully:', result);
                // Refresh the component after creation
                this.refreshComponent();
            })
            .catch(error => {
                this.error = 'Failed to create price book: ' + error.body.message;
                console.error('Error creating price book:', error);
            })
            .finally(() => {
                this.isCreatingPriceBook = false;
            });
    }

    handleViewPriceBook() {
        if (this.existingPriceBook && this.existingPriceBook.id) {
            // Open the price book in a new tab
            window.open(`/lightning/r/Pricebook2/${this.existingPriceBook.id}/view`, '_blank');
        }
    }

    handleSyncPriceBook() {
        if (!this.selectedRateCardId) {
            this.error = 'Please select a rate card first';
            return;
        }

        if (!this.hasExistingPriceBook) {
            // If no existing price book, just load the rates
            this.loadRates();
            return;
        }

        // If there's an existing price book, sync it
        this.isSyncingPriceBook = true;
        this.error = null;
        this.successMessage = null;

        refreshPriceBookFromMetronomeRates({ rateCardId: this.selectedRateCardId })
            .then(result => {
                this.successMessage = result;
                console.log('Price book synced successfully:', result);
                // Refresh the component after sync
                this.refreshComponent();
            })
            .catch(error => {
                this.error = 'Failed to sync price book: ' + error.body.message;
                console.error('Error syncing price book:', error);
            })
            .finally(() => {
                this.isSyncingPriceBook = false;
            });
    }

    handleDeletePriceBook() {
        if (!this.selectedRateCardId) {
            this.error = 'Please select a rate card first';
            return;
        }

        // Show confirmation dialog
        if (!confirm('Are you sure you want to delete this price book and all related products? This action cannot be undone.')) {
            return;
        }

        this.isDeletingPriceBook = true;
        this.error = null;
        this.successMessage = null;

        deletePriceBookAndRelatedRecords({ rateCardId: this.selectedRateCardId })
            .then(result => {
                this.successMessage = result;
                console.log('Price book deleted successfully:', result);
                // Refresh the component after deletion
                this.refreshComponent();
            })
            .catch(error => {
                this.error = 'Failed to delete price book: ' + error.body.message;
                console.error('Error deleting price book:', error);
            })
            .finally(() => {
                this.isDeletingPriceBook = false;
            });
    }

    // Helper method to convert Metronome price for display
    convertPriceForDisplay(rate) {
        if (!rate || !rate.rate || !rate.rate.price) {
            return 0;
        }
        
        // Check if the currency is USD (cents) - if so, divide by 100
        if (rate.rate.credit_type && 
            rate.rate.credit_type.name && 
            rate.rate.credit_type.name.includes('USD') && 
            rate.rate.credit_type.name.includes('cents')) {
            return (rate.rate.price / 100).toFixed(2);
        }
        
        // For other currencies, use the price as-is
        return rate.rate.price;
    }

    // Helper method to format pricing group values for display
    formatPricingGroupValues(pricingGroupValues) {
        if (!pricingGroupValues || Object.keys(pricingGroupValues).length === 0) {
            return [];
        }
        
        return Object.keys(pricingGroupValues).map(key => ({
            key: key,
            value: pricingGroupValues[key]
        }));
    }

    // Getter to create rates with converted prices for display
    get ratesWithConvertedPrices() {
        return this.rates.map(rate => ({
            ...rate,
            displayPrice: this.convertPriceForDisplay(rate),
            hasPrice: rate.rate && rate.rate.price !== null && rate.rate.price !== undefined,
            formattedPricingGroupValues: this.formatPricingGroupValues(rate.pricing_group_values)
        }));
    }

    // Method to refresh the entire component
    refreshComponent() {
        // Clear existing data
        this.hasExistingPriceBook = false;
        this.existingPriceBook = null;
        this.rates = [];
        this.priceBookEntriesMap = new Map();
        this.error = null;
        this.successMessage = null;
        
        // Use retry mechanism to ensure we get the latest price book data
        this.retryLoadRates(0);
    }

    // Retry mechanism to ensure we get updated price book entries
    retryLoadRates(attempt) {
        const maxAttempts = 5;
        const delay = 1000; // 1 second between attempts
        
        console.log(`Refreshing component after sync operation... (attempt ${attempt + 1}/${maxAttempts})`);
        
        // Load rates and check if we got fresh data
        this.loadRates().then(() => {
            // Check if we have rates loaded and price book entries
            if (this.rates && this.rates.length > 0 && this.priceBookEntriesMap.size > 0) {
                console.log('Successfully loaded fresh data after sync');
                return; // Success - we have fresh data
            }
            
            // If we don't have data yet and haven't exceeded max attempts, retry
            if (attempt < maxAttempts - 1) {
                console.log(`No fresh data yet, retrying in ${delay}ms...`);
                setTimeout(() => {
                    this.retryLoadRates(attempt + 1);
                }, delay);
            } else {
                console.log('Max retry attempts reached, proceeding with available data');
            }
        }).catch(error => {
            console.error('Error during retry load:', error);
            if (attempt < maxAttempts - 1) {
                setTimeout(() => {
                    this.retryLoadRates(attempt + 1);
                }, delay);
            }
        });
    }

    // Handle opening API configuration
    handleOpenApiConfig() {
        this.showApiConfig = true;
    }

    // Handle closing API configuration
    handleCloseApiConfig() {
        this.showApiConfig = false;
        // Refresh the component to reload rate cards with new configuration
        this.loadRateCards();
    }
}
