import { LightningElement, api } from 'lwc';
import { announce } from 'c/adpStudioUtils';

/**
 * Chooses one field of an object, optionally from a parent record (for example Owner.Name).
 * It shows the chosen field and a "Choose field" button; the button opens a pop-up window
 * (c-adp-field-browser) with a search box and a way to step into parent records.
 * Announces "change" with { value } where value is the full path (for example Owner.Name).
 * In many-field mode (multiple) it shows only a button with the count; the window has tick boxes, remembers
 * what was chosen before, and the picker announces "selectionchange" with { values } (every ticked path).
 */
export default class AdpFieldPicker extends LightningElement {
    /** Text shown above the chosen field. */
    @api label = 'Field';
    /** What the field is for: select, filter or sort. */
    @api purpose = 'select';
    /** Fields that cannot be offered, as a list of paths (for example fields already chosen). */
    @api excludedPaths = [];
    /** The object the path starts from. */
    @api objectApiName;
    /** The chosen path, such as Name or Owner.Name. */
    @api value = '';
    /** True to leave out the label above the chosen field (for compact rows). */
    @api hideLabel = false;
    /** True to choose several fields at once, with tick boxes. */
    @api multiple = false;
    /** In many-field mode, the paths chosen so far; they start ticked when the window opens. */
    @api selectedPaths = [];

    isOpen = false;

    get displayText() {
        return this.value || 'Choose a field';
    }

    get valueClass() {
        return this.value ? 'fb__text' : 'fb__text fb__text_empty';
    }

    get buttonLabel() {
        // In many-field mode the card heading already shows how many are chosen, so the button never repeats the count.
        if (this.multiple) {
            return 'Choose fields';
        }
        return this.value ? 'Change' : 'Choose field';
    }

    /** The label is shown only when asked for; filter rows hide it because their column headings are obvious. */
    get showLabel() {
        return !this.multiple && !this.hideLabel;
    }

    get singleMode() {
        return !this.multiple;
    }

    get noObject() {
        return !this.objectApiName;
    }

    handleOpen() {
        if (!this.noObject) {
            this.isOpen = true;
        }
    }

    handleClose(event) {
        event.stopPropagation();
        this.isOpen = false;
    }

    handleApply(event) {
        event.stopPropagation();
        this.isOpen = false;
        announce(this, 'selectionchange', { values: event.detail.values });
    }

    handleSelect(event) {
        event.stopPropagation();
        this.isOpen = false;
        announce(this, 'change', { value: event.detail.value });
    }
}