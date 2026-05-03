import { LightningElement, api, track } from 'lwc';
import { updateRecord } from 'lightning/uiRecordApi';

export default class ClaimValidationResult extends LightningElement {
    @api value;

    /* ===== Decision-state tracking ===== */
    @track decisionMade = false;
    @track decisionText = '';        // Empty when no decision yet
    @track decisionKind = '';        // 'approved' | 'rejected' | 'error'

    get decisionTextStyle() {
        let color = '#514f4d';
        if (this.decisionKind === 'approved') color = '#2e844a';
        else if (this.decisionKind === 'rejected') color = '#ba0517';
        else if (this.decisionKind === 'negotiation') color = '#514f4d';
        else if (this.decisionKind === 'error') color = '#ba0517';
        return `color: ${color}; font-size: 13px; font-weight: 600; margin-right: 8px;`;
    }

    get _result() {
        if (!this.value) return null;
        if (this.value.validationResult) return this.value.validationResult;
        return this.value;
    }

    get _coverageMsgs() {
        return (this._result && this._result.coverageIssueMessages) || [];
    }

    get _amountMsgs() {
        return (this._result && this._result.amountIssueMessages) || [];
    }

    get coverageIssueCount() { return this._coverageMsgs.length; }
    get amountIssueCount()   { return this._amountMsgs.length; }

    get hasCoverageIssues() { return this.coverageIssueCount > 0; }
    get hasAmountIssues()   { return this.amountIssueCount > 0; }
    get hasNoIssues()       { return !this.hasCoverageIssues && !this.hasAmountIssues; }

    get summaryText() {
        if (this._result && this._result.summary) {
            return this._result.summary;
        }
        const parts = [];
        if (this.hasCoverageIssues) parts.push(`${this.coverageIssueCount} coverage issue(s)`);
        if (this.hasAmountIssues)   parts.push(`${this.amountIssueCount} amount issue(s)`);
        return parts.length
            ? `Issues found: ${parts.join('; ')}.`
            : 'Claim validation complete.';
    }

    get headerIcon()        { return this.hasNoIssues ? 'utility:success' : 'utility:warning'; }
    get headerIconVariant() { return this.hasNoIssues ? 'success' : 'warning'; }

    get coverageMessages() {
        return this._coverageMsgs.map((text, idx) => ({ key: `cov-${idx}`, text }));
    }

    get amountMessages() {
        return this._amountMsgs.map((text, idx) => ({ key: `amt-${idx}`, text }));
    }

    /* ===== For the header strip badge (now using inline styles) ===== */
    get statusBadgeLabel() {
        return this.hasNoIssues ? 'APPROVED' : 'ACTION REQUIRED';
    }

    get statusBadgeStyle() {
        const bg = this.hasNoIssues ? '#2e844a' : '#ba0517';
        return `background: ${bg}; color: #ffffff; font-size: 10px; font-weight: 700; padding: 4px 8px; border-radius: 3px; letter-spacing: 0.4px; line-height: 1; white-space: nowrap; flex-shrink: 0; margin-left: 10px;`;
    }

    /* Kept for backward compatibility in case any legacy template references this */
    get statusBadgeClass() {
        return this.hasNoIssues
            ? 'electra-badge electra-badge-success'
            : 'electra-badge electra-badge-issue';
    }

    /* ===== Approve / Reject / Need More Details button handlers ===== */

    handleApprove() {
        if (this.decisionMade) return;
        this.updateClaimStatus('Approved', 'Claim approved', 'approved');
    }

    handleReject() {
        if (this.decisionMade) return;
        // Confirmation prompt for the destructive action
        // eslint-disable-next-line no-alert
        const confirmed = window.confirm('Reject this claim? This action cannot be undone from this panel.');
        if (!confirmed) return;
        this.updateClaimStatus('Rejected', 'Claim rejected', 'rejected');
    }

    handleNeedMoreDetails() {
        if (this.decisionMade) return;
        this.updateClaimStatus('Under Negotiation', 'More information requested', 'negotiation');
    }

    updateClaimStatus(newStatus, successText, kind) {
        const claimId = this._result && this._result.claimId;
        if (!claimId) {
            this.decisionKind = 'error';
            this.decisionText = 'Cannot update — Claim Id not available.';
            return;
        }

        const recordInput = {
            fields: {
                Id: claimId,
                Status: newStatus
            }
        };

        updateRecord(recordInput)
            .then(() => {
                this.decisionMade = true;
                this.decisionKind = kind;
                this.decisionText = successText;
            })
            .catch(error => {
                this.decisionKind = 'error';
                const detail = (error && error.body && error.body.message)
                    ? error.body.message
                    : 'Update failed. Please try again.';
                this.decisionText = detail;
            });
    }
}