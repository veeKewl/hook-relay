SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: pgcrypto; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;


--
-- Name: EXTENSION pgcrypto; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pgcrypto IS 'cryptographic functions';


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: application_api_keys; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.application_api_keys (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    application_id uuid NOT NULL,
    label character varying NOT NULL,
    lookup_id character varying NOT NULL,
    key_salt character varying NOT NULL,
    key_digest character varying NOT NULL,
    display_prefix character varying NOT NULL,
    revoked_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: applications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.applications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    workspace_id uuid NOT NULL,
    name character varying NOT NULL,
    description text,
    environment character varying DEFAULT 'development'::character varying NOT NULL,
    status character varying DEFAULT 'active'::character varying NOT NULL,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    supported_event_types text[]
);


--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: deliveries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.deliveries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    event_id uuid NOT NULL,
    webhook_endpoint_id uuid NOT NULL,
    application_id uuid NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    destination_url character varying NOT NULL,
    attempts_count integer DEFAULT 0 NOT NULL,
    current_attempt_id uuid,
    last_attempt_started_at timestamp(6) without time zone,
    last_enqueued_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT deliveries_valid_attempt_count CHECK (((attempts_count >= 0) AND (attempts_count <= 2))),
    CONSTRAINT deliveries_valid_status CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('processing'::character varying)::text, ('delivered'::character varying)::text, ('failed'::character varying)::text])))
);


--
-- Name: delivery_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.delivery_attempts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    delivery_id uuid NOT NULL,
    attempt_number integer NOT NULL,
    destination_url character varying NOT NULL,
    outcome character varying,
    http_status integer,
    duration_ms integer,
    error_category character varying,
    response_excerpt text,
    started_at timestamp(6) without time zone NOT NULL,
    completed_at timestamp(6) without time zone,
    send_authorized_at timestamp(6) without time zone,
    transport_closed_at timestamp(6) without time zone,
    request_started_at timestamp(6) without time zone
);


--
-- Name: event_subscriptions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.event_subscriptions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    webhook_endpoint_id uuid NOT NULL,
    event_type character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    application_id uuid NOT NULL,
    event_type character varying NOT NULL,
    payload jsonb NOT NULL,
    idempotency_key character varying,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT events_payload_object CHECK ((jsonb_typeof(payload) = 'object'::text))
);


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: webhook_endpoints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.webhook_endpoints (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    application_id uuid NOT NULL,
    name character varying NOT NULL,
    destination_url character varying NOT NULL,
    description text,
    status character varying DEFAULT 'active'::character varying NOT NULL,
    signing_secret_digest character varying NOT NULL,
    signing_secret_prefix character varying NOT NULL,
    secret_rotated_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    signing_secret_ciphertext text
);


--
-- Name: workspaces; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.workspaces (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name character varying NOT NULL,
    api_token character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: application_api_keys application_api_keys_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.application_api_keys
    ADD CONSTRAINT application_api_keys_pkey PRIMARY KEY (id);


--
-- Name: applications applications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.applications
    ADD CONSTRAINT applications_pkey PRIMARY KEY (id);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: deliveries deliveries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deliveries
    ADD CONSTRAINT deliveries_pkey PRIMARY KEY (id);


--
-- Name: delivery_attempts delivery_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_attempts
    ADD CONSTRAINT delivery_attempts_pkey PRIMARY KEY (id);


--
-- Name: event_subscriptions event_subscriptions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_subscriptions
    ADD CONSTRAINT event_subscriptions_pkey PRIMARY KEY (id);


--
-- Name: events events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT events_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: webhook_endpoints webhook_endpoints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_endpoints
    ADD CONSTRAINT webhook_endpoints_pkey PRIMARY KEY (id);


--
-- Name: workspaces workspaces_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workspaces
    ADD CONSTRAINT workspaces_pkey PRIMARY KEY (id);


--
-- Name: idx_on_webhook_endpoint_id_event_type_562d81d827; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_on_webhook_endpoint_id_event_type_562d81d827 ON public.event_subscriptions USING btree (webhook_endpoint_id, event_type);


--
-- Name: index_application_api_keys_on_application_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_application_api_keys_on_application_id ON public.application_api_keys USING btree (application_id);


--
-- Name: index_application_api_keys_on_lookup_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_application_api_keys_on_lookup_id ON public.application_api_keys USING btree (lookup_id);


--
-- Name: index_applications_on_workspace_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_applications_on_workspace_id ON public.applications USING btree (workspace_id);


--
-- Name: index_applications_on_workspace_id_and_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_applications_on_workspace_id_and_lower_name ON public.applications USING btree (workspace_id, lower((name)::text)) WHERE ((status)::text = 'active'::text);


--
-- Name: index_applications_on_workspace_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_applications_on_workspace_id_and_status ON public.applications USING btree (workspace_id, status);


--
-- Name: index_deliveries_on_application_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_deliveries_on_application_id ON public.deliveries USING btree (application_id);


--
-- Name: index_deliveries_on_application_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_deliveries_on_application_id_and_created_at ON public.deliveries USING btree (application_id, created_at);


--
-- Name: index_deliveries_on_event_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_deliveries_on_event_id ON public.deliveries USING btree (event_id);


--
-- Name: index_deliveries_on_event_id_and_webhook_endpoint_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_deliveries_on_event_id_and_webhook_endpoint_id ON public.deliveries USING btree (event_id, webhook_endpoint_id);


--
-- Name: index_deliveries_on_status_and_last_attempt_started_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_deliveries_on_status_and_last_attempt_started_at ON public.deliveries USING btree (status, last_attempt_started_at);


--
-- Name: index_deliveries_on_webhook_endpoint_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_deliveries_on_webhook_endpoint_id ON public.deliveries USING btree (webhook_endpoint_id);


--
-- Name: index_deliveries_pending_dispatch; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_deliveries_pending_dispatch ON public.deliveries USING btree (last_enqueued_at, created_at, id) WHERE ((status)::text = 'pending'::text);


--
-- Name: index_delivery_attempts_on_delivery_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_delivery_attempts_on_delivery_id ON public.delivery_attempts USING btree (delivery_id);


--
-- Name: index_delivery_attempts_on_delivery_id_and_attempt_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_delivery_attempts_on_delivery_id_and_attempt_number ON public.delivery_attempts USING btree (delivery_id, attempt_number);


--
-- Name: index_delivery_attempts_on_delivery_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_delivery_attempts_on_delivery_id_and_id ON public.delivery_attempts USING btree (delivery_id, id);


--
-- Name: index_event_subscriptions_on_webhook_endpoint_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_event_subscriptions_on_webhook_endpoint_id ON public.event_subscriptions USING btree (webhook_endpoint_id);


--
-- Name: index_events_on_application_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_application_id ON public.events USING btree (application_id);


--
-- Name: index_events_on_application_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_application_id_and_created_at ON public.events USING btree (application_id, created_at);


--
-- Name: index_events_on_application_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_events_on_application_id_and_id ON public.events USING btree (application_id, id);


--
-- Name: index_events_on_application_id_and_idempotency_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_events_on_application_id_and_idempotency_key ON public.events USING btree (application_id, idempotency_key) WHERE (idempotency_key IS NOT NULL);


--
-- Name: index_webhook_endpoints_on_application_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_webhook_endpoints_on_application_id ON public.webhook_endpoints USING btree (application_id);


--
-- Name: index_webhook_endpoints_on_application_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_webhook_endpoints_on_application_id_and_id ON public.webhook_endpoints USING btree (application_id, id);


--
-- Name: index_webhook_endpoints_on_application_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_webhook_endpoints_on_application_id_and_status ON public.webhook_endpoints USING btree (application_id, status);


--
-- Name: index_workspaces_on_api_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_workspaces_on_api_token ON public.workspaces USING btree (api_token);


--
-- Name: deliveries deliveries_current_attempt_ownership_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deliveries
    ADD CONSTRAINT deliveries_current_attempt_ownership_fk FOREIGN KEY (id, current_attempt_id) REFERENCES public.delivery_attempts(delivery_id, id) ON DELETE SET NULL (current_attempt_id);


--
-- Name: deliveries deliveries_endpoint_tenant_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deliveries
    ADD CONSTRAINT deliveries_endpoint_tenant_fk FOREIGN KEY (application_id, webhook_endpoint_id) REFERENCES public.webhook_endpoints(application_id, id);


--
-- Name: deliveries deliveries_event_tenant_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deliveries
    ADD CONSTRAINT deliveries_event_tenant_fk FOREIGN KEY (application_id, event_id) REFERENCES public.events(application_id, id);


--
-- Name: deliveries fk_rails_37cc1ddcaf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deliveries
    ADD CONSTRAINT fk_rails_37cc1ddcaf FOREIGN KEY (event_id) REFERENCES public.events(id);


--
-- Name: deliveries fk_rails_42b3f42e1b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deliveries
    ADD CONSTRAINT fk_rails_42b3f42e1b FOREIGN KEY (application_id) REFERENCES public.applications(id);


--
-- Name: events fk_rails_5502771cf0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT fk_rails_5502771cf0 FOREIGN KEY (application_id) REFERENCES public.applications(id);


--
-- Name: deliveries fk_rails_5e8e6252ee; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deliveries
    ADD CONSTRAINT fk_rails_5e8e6252ee FOREIGN KEY (webhook_endpoint_id) REFERENCES public.webhook_endpoints(id);


--
-- Name: event_subscriptions fk_rails_95dcf07d3b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_subscriptions
    ADD CONSTRAINT fk_rails_95dcf07d3b FOREIGN KEY (webhook_endpoint_id) REFERENCES public.webhook_endpoints(id);


--
-- Name: applications fk_rails_a931e489df; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.applications
    ADD CONSTRAINT fk_rails_a931e489df FOREIGN KEY (workspace_id) REFERENCES public.workspaces(id);


--
-- Name: delivery_attempts fk_rails_cd1ebe6965; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_attempts
    ADD CONSTRAINT fk_rails_cd1ebe6965 FOREIGN KEY (delivery_id) REFERENCES public.deliveries(id);


--
-- Name: application_api_keys fk_rails_d88dd22112; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.application_api_keys
    ADD CONSTRAINT fk_rails_d88dd22112 FOREIGN KEY (application_id) REFERENCES public.applications(id);


--
-- Name: webhook_endpoints fk_rails_dd2846ce41; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_endpoints
    ADD CONSTRAINT fk_rails_dd2846ce41 FOREIGN KEY (application_id) REFERENCES public.applications(id);


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261208000013'),
('20261208000012'),
('20261208000011'),
('20261208000010'),
('20261208000009'),
('20261208000008'),
('20261208000007'),
('20261208000006'),
('20261208000005'),
('20261208000004'),
('20261208000003'),
('20261208000002'),
('20261208000001'),
('20261207000003'),
('20261207000002'),
('20261207000001'),
('20261130043539'),
('20261130043538'),
('20261130043526');

