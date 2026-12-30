import { LightningElement, api } from 'lwc';

/**
 * Shows one line per CSV column where the user picks the field it fills and, for lookups,
 * how the parent record is found. It only displays what the wizard gives it and reports changes
 * with a "mappingchange" event: detail {column, name, value}.
 */
export default class CsvImportFieldMapping extends LightningElement {
    /** One entry per column, prepared by csvImportWizard. */
    @api rows = [];
    /** The fields the user can pick, as combobox options. */
    @api fieldOptions = [];

    handleChange(event) {
        const { column, name } = event.target.dataset;
        this.dispatchEvent(
            new CustomEvent('mappingchange', {
                detail: { column: Number(column), name, value: event.detail.value }
            })
        );
    }
}
