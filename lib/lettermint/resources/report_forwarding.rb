# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # DMARC and complaint report forwarding of a project. Uses the team token.
    class ReportForwarding < Resource
      # Returns the report forwarding settings.
      #
      # @return [Types::GetReportForwardingResponse]
      def retrieve(project_id, timeout: nil)
        request("GET /projects/{projectId}/report-forwarding", "projects.report_forwarding.retrieve",
                path: { "projectId" => project_id }, timeout:)
      end

      # Sets the address that receives the reports.
      #
      # @param params [Hash] see {Types::ReportForwardingRequest}
      # @return [Types::UpdateReportForwardingResponse]
      def update(project_id, timeout: nil, **params)
        request("PUT /projects/{projectId}/report-forwarding", "projects.report_forwarding.update",
                path: { "projectId" => project_id }, body: params, timeout:)
      end

      # Disables report forwarding.
      #
      # @return [nil]
      def delete(project_id, timeout: nil)
        request("DELETE /projects/{projectId}/report-forwarding", "projects.report_forwarding.delete",
                path: { "projectId" => project_id }, timeout:)
      end

      # Confirms the address with the code that was sent to it.
      #
      # @param params [Hash] see {Types::VerifyReportForwardingRequest}
      # @return [Types::VerifyReportForwardingResponse]
      def verify(project_id, timeout: nil, **params)
        request("POST /projects/{projectId}/report-forwarding/verify", "projects.report_forwarding.verify",
                path: { "projectId" => project_id }, body: params, timeout:)
      end

      # Sends a new verification code to the address.
      #
      # @return [Types::ResendReportForwardingCodeResponse]
      def resend_code(project_id, timeout: nil)
        request("POST /projects/{projectId}/report-forwarding/resend-code", "projects.report_forwarding.resend_code",
                path: { "projectId" => project_id }, timeout:)
      end
    end
  end
end
