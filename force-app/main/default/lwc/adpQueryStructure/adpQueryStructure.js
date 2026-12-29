import { LightningElement, api } from 'lwc';
import { countConditions } from 'c/adpStudioUtils';

/** The mark shown next to a field that comes from a parent record. */
const PARENT_MARK = '(Parent)';

/**
 * A read-only outline of the query being built: the object, the fields, the child lists, how many conditions
 * there are and the sort rules. It only shows the query (nothing here can be edited), so there is still exactly
 * one place to choose the object and one to choose the fields.
 */
export default class AdpQueryStructure extends LightningElement {
    /** The object the query reads from. */
    @api objectApiName;
    /** The main query's choices: { selection, filter, orderBy }. */
    @api query;
    /** The child lists, as kept by the screen: [{ key, relationshipName, selection }]. */
    @api childQueries = [];

    get hasObject() {
        return Boolean(this.objectApiName);
    }

    get fields() {
        const chosen = this.query && this.query.selection && this.query.selection.fields ? this.query.selection.fields : [];
        return chosen.map((item, index) => {
            const isParent = item.fieldPath.includes('.');
            return { key: item.fieldPath + index, text: item.fieldPath, mark: isParent ? PARENT_MARK : '' };
        });
    }

    get fieldsTitle() {
        return 'Fields (' + this.fields.length + ')';
    }

    get children() {
        return (this.childQueries || []).map((child) => {
            const count = child.selection && child.selection.fields ? child.selection.fields.length : 0;
            return {
                key: child.key || child.relationshipName,
                text: child.relationshipName,
                detail: count + (count === 1 ? ' field' : ' fields')
            };
        });
    }

    get childrenTitle() {
        return 'Child lists (' + this.children.length + ')';
    }

    get hasChildren() {
        return this.children.length > 0;
    }

    get conditionsTitle() {
        const count = countConditions(this.query && this.query.filter);
        return 'Conditions (' + count + ')';
    }

    get sortRules() {
        const rules = this.query && this.query.orderBy ? this.query.orderBy : [];
        return rules.map((rule, index) => ({
            key: rule.fieldPath + index,
            text: rule.fieldPath,
            detail: rule.direction === 'DESCENDING' ? 'Z to A' : 'A to Z'
        }));
    }

    get sortTitle() {
        return 'Order by (' + this.sortRules.length + ')';
    }
}