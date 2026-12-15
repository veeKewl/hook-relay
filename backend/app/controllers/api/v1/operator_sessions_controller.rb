module Api
  module V1
    class OperatorSessionsController < BaseController
      include PrivateOperatorAccess

      before_action :require_private_operator_ingress, only: %i[csrf create]
      before_action :assign_operator_session, only: %i[csrf create]
      before_action :authenticate_private_operator!, only: %i[show workspace destroy]
      before_action :verify_operator_csrf!, only: %i[create workspace destroy]

      rescue_from OperatorLoginWindow::Limited do |error|
        response.headers["Retry-After"] = error.retry_after.to_s
        render_error(:rate_limited, "Too many sign-in attempts", status: :too_many_requests)
      end

      rescue_from ActiveRecord::ConnectionNotEstablished, ActiveRecord::ConnectionTimeoutError,
        ActiveRecord::ConnectionFailed do
        render_error(:authentication_unavailable, "Sign-in temporarily unavailable", status: :service_unavailable)
      end

      def csrf
        if request.origin.present? && request.origin != operator_origin
          render_error(:invalid_csrf, "Refresh and try again", status: :forbidden)
          return
        end

        binding = operator_csrf_binding || new_operator_csrf_context
        token = csrf_verifier.generate(binding, purpose: CSRF_PURPOSE, expires_in: 10.minutes)
        render json: { data: { csrf_token: token } }
      end

      def create
        email, password = params.values_at(:email, :password)
        operator = authenticate_credentials(email, password)
        unless operator
          render_error(:unauthenticated, "Invalid sign-in credentials", status: :unauthorized)
          return
        end

        session, token = Operators::Sessions.sign_in!(operator, previous_session: Current.operator_session,
          request_id: request.request_id)
        set_operator_cookie(SESSION_COOKIE, token, expires: session.expires_at)
        clear_operator_cookie(CONTEXT_COOKIE)
        render_session(session)
      rescue ActiveRecord::RecordNotFound
        render_error(:unauthenticated, "Invalid sign-in credentials", status: :unauthorized)
      end

      def show
        render_session(Current.operator_session)
      end

      def workspace
        selected = Current.operator.active_workspaces.find(params[:workspace_id])
        session, token = Operators::Sessions.select_workspace!(Current.operator_session, selected,
          request_id: request.request_id)
        set_operator_cookie(SESSION_COOKIE, token, expires: session.expires_at)
        render_session(session)
      end

      def destroy
        Operators::Sessions.sign_out!(Current.operator_session, request_id: request.request_id)
        clear_operator_cookie(SESSION_COOKIE)
        clear_operator_cookie(CONTEXT_COOKIE)
        head :no_content
      end

      private

      def authenticate_credentials(email, password)
        return unless email.is_a?(String) && email.bytesize.between?(1, 254) &&
          password.is_a?(String) && password.bytesize.between?(1, 72)

        OperatorLoginWindow.authenticate(email: email.strip.downcase, password:, remote_ip: request.remote_ip.to_s)
      end

      def render_session(session)
        operator = session.operator
        workspaces = operator.active_workspaces.to_a
        selected_workspace = workspaces.find { |workspace| workspace.id == session.selected_workspace_id }
        render json: { data: {
          operator: {
            id: operator.id,
            email: operator.normalized_email,
            operations_maintainer: operator.operations_maintainer
          },
          workspaces: workspaces.map { |workspace| { id: workspace.id, name: workspace.name } },
          selected_workspace_id: selected_workspace&.id
        } }
      end
    end
  end
end
