import { LightningElement, api } from 'lwc';
import { announce } from 'c/adpStudioUtils';

/** Most example records shown, so the tab stays short. */
const MAX_SAMPLES = 5;

/**
 * The "Preview" tab: shows the finished query, a few example records, and any warnings, plus the record
 * count with its own button (counting a very large object can be slow, so it never runs by itself).
 * It only displays what it is given; the parent runs the check and the count.
 * Announces "count" when the person presses Count records.
 */
export default class AdpSoqlPreview extends LightningElement {
    /** The answer from the check: { generatedSoql, sampleJson, warnings }. */
    @api result;
    /** A problem found by the check, in plain words. */
    @api errorMessage;
    /** True while the check is running. */
    @api isChecking = false;
    /** The number of records found. Only meaningful when countDone is true; null means it could not be counted. */
    @api recordCount;
    /** True once a count has been tried for the current query. */
    @api countDone = false;
    /** True while the count is running. */
    @api isCounting = false;
    /** A problem found while counting, in plain words. */
    @api countError;

    get hasResult() {
        return Boolean(this.result) && !this.errorMessage;
    }

    get hasWarnings() {
        return Boolean(this.result && this.result.warnings && this.result.warnings.length);
    }

    get warnings() {
        return (this.result.warnings || []).map((text, index) => ({ key: 'warning-' + index, text }));
    }

    get countText() {
        if (!this.countDone) {
            return 'Not counted yet';
        }
        return this.recordCount === null || this.recordCount === undefined
            ? 'Could not be counted. The query may be too large to count quickly.'
            : String(this.recordCount);
    }

    get countDisabled() {
        return this.isCounting;
    }

    handleCount() {
        announce(this, 'count');
    }

    get sampleText() {
        if (!this.result || !this.result.sampleJson) {
            return '';
        }
        try {
            const records = JSON.parse(this.result.sampleJson)
                .slice(0, MAX_SAMPLES)
                .map((record) => {
                    const { attributes, ...rest } = record;
                    return rest;
                });
            return records.length ? JSON.stringify(records, null, 2) : '';
        } catch (error) {
            return '';
        }
    }

    get hasSample() {
        return this.sampleText !== '';
    }

    get isIdle() {
        return !this.isChecking && !this.hasResult && !this.errorMessage;
    }
}