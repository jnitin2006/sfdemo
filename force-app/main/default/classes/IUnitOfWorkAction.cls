/**
 * Interface for actions that execute after Unit of Work DML completes successfully.
 *
 * Use this when you need something to happen only AFTER all records have been
 * committed to the database (e.g., publish a platform event, enqueue a job).
 *
 * Example:
 *   public class PublishEventAction implements IUnitOfWorkAction {
 *       private final SObject event;
 *       public PublishEventAction(SObject event) { this.event = event; }
 *       public void doAction() { EventBus.publish(event); }
 *   }
 *
 *   ctx.UnitOfWork.registerPostSubmitAction(new PublishEventAction(myEvent));
 */
public interface IUnitOfWorkAction {

    /** Called by the Unit of Work after all DML succeeds. */
    void doAction();
}