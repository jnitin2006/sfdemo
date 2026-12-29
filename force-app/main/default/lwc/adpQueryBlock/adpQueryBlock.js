import { LightningElement, api } from 'lwc';
import { announce, countConditions } from 'c/adpStudioUtils';

/**
 * One complete query block: FROM on top (supplied by the parent through the "from" slot), then tabs for
 * Fields (SELECT), Filters (WHERE) and Sort (ORDER BY). The same block is used for the main query and for
 * every child list, so both look and behave the same.
 * Announces "change" with { patch } where patch holds only what changed (selection, filter or orderBy).
 */
export default class AdpQueryBlock extends LightningElement {
    /** The object this block queries. Nothing below can be picked until it is set. */
    @api objectApiName;
    /** The block's content: { selection, filter, orderBy }. */
    @api query;
    /** True when "found by another query" conditions may be offered (main query only). */
    @api allowSubquery = false;

    get selection() {
        return this.query ? this.query.selection : undefined;
    }

    get filter() {
        return this.query ? this.query.filter : undefined;
    }

    get orderBy() {
        return this.query ? this.query.orderBy : [];
    }

    get fieldsMeta() {
        const count = this.selection && this.selection.fields ? this.selection.fields.length : 0;
        return count + ' selected';
    }

    get filtersMeta() {
        const count = countConditions(this.filter);
        return count + (count === 1 ? ' condition' : ' conditions');
    }

    get sortMeta() {
        const count = this.orderBy ? this.orderBy.length : 0;
        return count + (count === 1 ? ' rule' : ' rules');
    }

    get hasObject() {
        return Boolean(this.objectApiName);
    }

    // A dropdown inside also sends its own plain 'change' event that bubbles up; only events that carry our data count.
    handleSelection(event) {
        event.stopPropagation();
        if (!event.detail || event.detail.selection === undefined) {
            return;
        }
        announce(this, 'change', { patch: { selection: event.detail.selection } });
    }

    handleFilter(event) {
        event.stopPropagation();
        if (!event.detail || event.detail.group === undefined) {
            return;
        }
        announce(this, 'change', { patch: { filter: event.detail.group } });
    }

    handleOrderBy(event) {
        event.stopPropagation();
        if (!event.detail || event.detail.orderBy === undefined) {
            return;
        }
        announce(this, 'change', { patch: { orderBy: event.detail.orderBy } });
    }
}