import { LightningElement, api } from 'lwc';
import getChildListOptions from '@salesforce/apex/ADP_SoqlStudioController.getChildListOptions';
import { LIMITS, emptyChildQuery, readableError, announce } from 'c/adpStudioUtils';

/**
 * The "Child lists" tab: related records shown under each main record (for example the Contacts of each
 * Account). A list on the left shows the child lists added so far; the query block on the right edits the
 * selected one. Announces "change" with { childQueries } in the recipe's shape.
 */
export default class AdpChildListSection extends LightningElement {
    /** The child lists so far, in the recipe's shape. */
    @api childQueries = [];

    selectedKey;
    pendingName = '';
    errorMessage;
    childObjectByName = {};
    labelByName = {};
    _parentObject;

    /** The main object the child lists hang under. Changing it loads that object's child lists. */
    @api
    get parentObject() {
        return this._parentObject;
    }
    set parentObject(newValue) {
        if (newValue === this._parentObject) {
            return;
        }
        this._parentObject = newValue;
        this.loadChildLists();
    }

    get items() {
        return this.childQueries || [];
    }

    get hasItems() {
        return this.items.length > 0;
    }

    get usedNames() {
        return this.items.map((item) => item.relationshipName);
    }

    get navItems() {
        return this.items.map((item) => ({
            key: item.key,
            name: item.key,
            label: this.labelByName[item.relationshipName] || item.relationshipName,
            selected: item.key === this.activeKey
        }));
    }

    /** The child list being edited: the chosen one, or the first when none is chosen yet. */
    get activeKey() {
        const stillThere = this.items.some((item) => item.key === this.selectedKey);
        return stillThere ? this.selectedKey : this.items.length ? this.items[0].key : undefined;
    }

    get activeChild() {
        return this.items.find((item) => item.key === this.activeKey);
    }

    get activeChildObject() {
        return this.activeChild ? this.childObjectByName[this.activeChild.relationshipName] : undefined;
    }

    get activeTitle() {
        const child = this.activeChild;
        return child ? this.labelByName[child.relationshipName] || child.relationshipName : '';
    }

    get addDisabled() {
        return !this.pendingName || this.items.length >= LIMITS.MAX_CHILD_QUERIES;
    }

    get limitReached() {
        return this.items.length >= LIMITS.MAX_CHILD_QUERIES;
    }

    get limitMessage() {
        return 'You can add up to ' + LIMITS.MAX_CHILD_QUERIES + ' child lists.';
    }

    get noObject() {
        return !this.parentObject;
    }

    /** Learns the child object and a friendly name for each child list of the main object. */
    async loadChildLists() {
        this.errorMessage = undefined;
        this.childObjectByName = {};
        this.labelByName = {};
        if (!this.parentObject) {
            return;
        }
        try {
            const lists = await getChildListOptions({ objectApiName: this.parentObject });
            const objects = {};
            const labels = {};
            lists.forEach((item) => {
                objects[item.relationshipName] = item.childObject;
                labels[item.relationshipName] = item.label;
            });
            this.childObjectByName = objects;
            this.labelByName = labels;
        } catch (error) {
            this.errorMessage = readableError(error);
        }
    }

    handlePick(event) {
        this.pendingName = event.detail.value;
    }

    handleAdd() {
        if (!this.pendingName) {
            return;
        }
        const added = emptyChildQuery(this.pendingName);
        this.selectedKey = added.key;
        this.pendingName = '';
        announce(this, 'change', { childQueries: [...this.items, added] });
    }

    handleSelect(event) {
        this.selectedKey = event.detail.name;
    }

    handleBlockChange(event) {
        event.stopPropagation();
        if (!event.detail || event.detail.patch === undefined) {
            return;
        }
        const key = this.activeKey;
        announce(this, 'change', {
            childQueries: this.items.map((item) => (item.key === key ? { ...item, ...event.detail.patch } : item))
        });
    }

    handleRemove() {
        const key = this.activeKey;
        this.selectedKey = undefined;
        announce(this, 'change', { childQueries: this.items.filter((item) => item.key !== key) });
    }
}