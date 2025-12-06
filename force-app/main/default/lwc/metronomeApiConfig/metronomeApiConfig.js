import { LightningElement, track } from 'lwc';
import getConfig from '@salesforce/apex/MetronomeConfigController.getConfig';
import saveConfig from '@salesforce/apex/MetronomeConfigController.saveConfig';
import clearConfig from '@salesforce/apex/MetronomeConfigController.clearConfig';

export default class MetronomeApiConfig extends LightningElement {
    @track apiToken = '';
    @track commitProductId = '';
    @track isLoading = false;
    @track error = null;
    @track successMessage = null;
    @track showConfigForm = false;
    @track showCurrentConfig = true;

    connectedCallback() {
        this.loadCurrentConfig();
    }

    get hasApiToken() {
        return this.apiToken && this.apiToken.length > 0;
    }

    get maskedApiToken() {
        if (!this.apiToken || this.apiToken.length < 10) {
            return '***';
        }
        return this.apiToken.substring(0, 6) + '...' + this.apiToken.substring(this.apiToken.length - 4);
    }

    loadCurrentConfig() {
        this.isLoading = true;
        this.error = null;
        this.successMessage = null;

        getConfig()
            .then(result => {
                this.apiToken = result.apiToken || '';
                this.commitProductId = result.commitProductId || '';
                this.showCurrentConfig = true;
                this.showConfigForm = false;
            })
            .catch(error => {
                this.error = 'Failed to load configuration: ' + error.body.message;
                // Show form if no config exists
                this.showConfigForm = true;
                this.showCurrentConfig = false;
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleApiTokenChange(event) {
        this.apiToken = event.target.value;
        this.clearMessages();
    }

    handleCommitProductIdChange(event) {
        this.commitProductId = event.target.value;
        this.clearMessages();
    }


    handleSaveConfig() {
        // Allow saving empty API token to clear configuration

        this.isLoading = true;
        this.error = null;
        this.successMessage = null;

        saveConfig({
            apiToken: this.apiToken,
            apiBaseUrl: '',
            defaultRateCardId: '',
            commitProductId: this.commitProductId
        })
            .then(result => {
                this.successMessage = result;
                this.showCurrentConfig = true;
                this.showConfigForm = false;
                // Reload the current config to show the masked token
                setTimeout(() => {
                    this.loadCurrentConfig();
                }, 1000);
            })
            .catch(error => {
                this.error = 'Failed to save configuration: ' + error.body.message;
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleClearConfig() {
        this.isLoading = true;
        this.error = null;
        this.successMessage = null;

        clearConfig()
            .then(result => {
                this.successMessage = result;
                this.apiToken = '';
                this.commitProductId = '';
                this.showCurrentConfig = true;
                this.showConfigForm = false;
                // Reload the current config to show cleared state
                setTimeout(() => {
                    this.loadCurrentConfig();
                }, 1000);
            })
            .catch(error => {
                this.error = 'Failed to clear configuration: ' + error.body.message;
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleEditConfig() {
        this.showConfigForm = true;
        this.showCurrentConfig = false;
        this.clearMessages();
    }

    handleCancel() {
        this.showConfigForm = false;
        this.showCurrentConfig = true;
        this.clearMessages();
        // Reset form values
        this.apiToken = '';
    }

    clearMessages() {
        this.error = null;
        this.successMessage = null;
    }

    handleClose() {
        // Dispatch close event to parent component
        const closeEvent = new CustomEvent('close');
        this.dispatchEvent(closeEvent);
    }
}
