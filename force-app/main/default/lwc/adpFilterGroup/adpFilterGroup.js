import { LightningElement, api } from 'lwc';
import { LIMITS, RECIPE, emptyCondition, emptyFilterGroup, announce } from 'c/adpStudioUtils';

const COMBINE_OPTIONS = [
    { label: 'AND', title: 'All of these must match', value: RECIPE.ALL_OF },
    { label: 'OR', title: 'Any one of these may match', value: RECIPE.ANY_OF }
];

/**
 * A group of filters joined by "All of" (AND) or "Any of" (OR), which may be flipped with "Not".
 * A group can hold filter rows and smaller groups, which is how nested conditions are built.
 * This component uses itself for the smaller groups.
 * Announces "change" with { group } and, for a smaller group, "remove" with no detail.
 */
export default class AdpFilterGroup extends LightningElement {
    /** The object the filter fields start from. */
    @api objectApiName;
    /** The group as saved in the recipe. */
    @api group;
    /** True when "found by another query" conditions may be offered (not allowed inside such a query). */
    @api allowSubquery = false;
    /** True for the outermost group, which cannot be removed. */
    @api isRoot = false;
    /** How many groups deep this one sits (the outermost is 1). */
    @api depth = 1;

    get combineChoices() {
        const current = this.group && this.group.combineWith;
        return COMBINE_OPTIONS.map((option) => {
            const pressed = option.value === current;
            return {
                ...option,
                pressed,
                className: pressed ? 'fg__seg-btn fg__seg-btn_on' : 'fg__seg-btn'
            };
        });
    }

    get conditions() {
        return (this.group && this.group.conditions) || [];
    }

    get childGroups() {
        return (this.group && this.group.groups) || [];
    }

    get childDepth() {
        return Number(this.depth) + 1;
    }

    get isEmpty() {
        return this.conditions.length === 0 && this.childGroups.length === 0;
    }

    get canAddGroup() {
        return Number(this.depth) < LIMITS.MAX_FILTER_NESTING;
    }

    get notLabel() {
        return this.group && this.group.isNegated ? 'Not: flips the meaning (on)' : 'Not: flips the meaning (off)';
    }

    get notClass() {
        return this.group && this.group.isNegated ? 'fg__btn fg__btn_on' : 'fg__btn';
    }

    get notPressed() {
        return Boolean(this.group && this.group.isNegated);
    }

    get canRemove() {
        return !this.isRoot;
    }

    /** Sends a changed copy of the group to the parent. */
    publish(patch) {
        announce(this, 'change', { group: { ...this.group, ...patch } });
    }

    handleCombine(event) {
        this.publish({ combineWith: event.currentTarget.dataset.value });
    }

    handleNot() {
        this.publish({ isNegated: !this.group.isNegated });
    }

    handleAddFilter() {
        this.publish({ conditions: [...this.conditions, emptyCondition()] });
    }

    handleAddGroup() {
        this.publish({ groups: [...this.childGroups, emptyFilterGroup()] });
    }

    handleConditionChange(event) {
        event.stopPropagation();
        if (!event.detail || event.detail.condition === undefined) {
            return;
        }
        const key = event.target.dataset.key;
        this.publish({
            conditions: this.conditions.map((item) => (item.key === key ? event.detail.condition : item))
        });
    }

    handleConditionRemove(event) {
        event.stopPropagation();
        const key = event.target.dataset.key;
        this.publish({ conditions: this.conditions.filter((item) => item.key !== key) });
    }

    handleGroupChange(event) {
        event.stopPropagation();
        if (!event.detail || event.detail.group === undefined) {
            return;
        }
        const key = event.target.dataset.key;
        this.publish({ groups: this.childGroups.map((item) => (item.key === key ? event.detail.group : item)) });
    }

    handleGroupRemove(event) {
        event.stopPropagation();
        const key = event.target.dataset.key;
        this.publish({ groups: this.childGroups.filter((item) => item.key !== key) });
    }

    handleRemoveSelf() {
        announce(this, 'remove');
    }
}