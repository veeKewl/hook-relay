class TrackWebhookDestinationRevisions < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      CREATE FUNCTION track_webhook_destination_revision() RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN
        IF NEW.destination_url IS DISTINCT FROM OLD.destination_url THEN
          NEW.destination_revision := OLD.destination_revision + 1;
        ELSE
          NEW.destination_revision := OLD.destination_revision;
        END IF;
        RETURN NEW;
      END
      $$;
      CREATE TRIGGER webhook_destination_revision
      BEFORE UPDATE OF destination_url, destination_revision ON webhook_endpoints
      FOR EACH ROW EXECUTE FUNCTION track_webhook_destination_revision();
    SQL
  end

  def down
    execute "DROP TRIGGER webhook_destination_revision ON webhook_endpoints"
    execute "DROP FUNCTION track_webhook_destination_revision()"
  end
end
