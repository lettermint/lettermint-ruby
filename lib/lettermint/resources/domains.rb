# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # Sending domains. Uses the team token.
    class Domains < Resource
      # Lists domains, one page at a time.
      #
      # @param query [Hash] see {Types::ListDomainsQuery}
      # @return [Types::ListDomainsResponse]
      def list(timeout: nil, **query)
        request("GET /domains", "domains.list", query:, timeout:)
      end

      # Yields every domain, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListDomainsQuery}
      # @yieldparam item [Types::DomainListData]
      # @return [self, Enumerator<Types::DomainListData>] an Enumerator when no block is given
      def each(timeout: nil, **query, &)
        paginate("GET /domains", "domains.each", query:, timeout:, &)
      end

      # Adds a domain. The response lists the DNS records to add.
      #
      # @param params [Hash] see {Types::StoreDomainData}
      # @return [Types::DomainData]
      def create(timeout: nil, **params)
        request("POST /domains", "domains.create", body: params, timeout:)
      end

      # Returns a domain.
      #
      # @param query [Hash] see {Types::GetDomainQuery}
      # @return [Types::DomainData]
      def retrieve(domain_id, timeout: nil, **query)
        request("GET /domains/{domainId}", "domains.retrieve", path: { "domainId" => domain_id }, query:, timeout:)
      end

      # Deletes a domain.
      #
      # @return [Types::MessageResponse]
      def delete(domain_id, timeout: nil)
        request("DELETE /domains/{domainId}", "domains.delete", path: { "domainId" => domain_id }, timeout:)
      end

      # Checks every DNS record of the domain.
      #
      # @return [Types::DnsVerificationSuccessResponse]
      def verify_dns_records(domain_id, timeout: nil)
        request("POST /domains/{domainId}/dns-records/verify", "domains.verify_dns_records",
                path: { "domainId" => domain_id }, timeout:)
      end

      # Checks one DNS record of the domain.
      #
      # @return [Types::MessageResponse]
      def verify_dns_record(domain_id, record_id, timeout: nil)
        request("POST /domains/{domainId}/dns-records/{recordId}/verify", "domains.verify_dns_record",
                path: { "domainId" => domain_id, "recordId" => record_id }, timeout:)
      end

      # Replaces the projects that may send from the domain.
      #
      # @param params [Hash] see {Types::UpdateDomainProjectsData}
      # @return [Types::DomainMutationResponse]
      def update_projects(domain_id, timeout: nil, **params)
        request("PUT /domains/{domainId}/projects", "domains.update_projects",
                path: { "domainId" => domain_id }, body: params, timeout:)
      end

      # Starts moving a `legacy_txt` domain to managed DKIM.
      #
      # The response lists two new DKIM CNAME records (`verification_scope` `migration`) to add to your DNS. The
      # current DKIM TXT record keeps signing until the upgrade completes. When `dkim_transition.state` is
      # `ready_to_activate`, call {#activate_dkim_upgrade}. Calling this again returns the upgrade in progress; a
      # domain that already uses managed DKIM is returned unchanged.
      #
      # @return [Types::DomainMutationResponse]
      def start_dkim_upgrade(domain_id, timeout: nil)
        request("POST /domains/{domainId}/dkim/upgrade", "domains.start_dkim_upgrade",
                path: { "domainId" => domain_id }, timeout:)
      end

      # Cancels the managed DKIM upgrade and removes its DKIM CNAME records.
      #
      # The domain keeps its DKIM TXT record. An upgrade cannot be cancelled after its grace period started (HTTP
      # 422). Without an upgrade in progress nothing changes, and a key rotation is never cancelled.
      #
      # @return [Types::DomainMutationResponse]
      def cancel_dkim_upgrade(domain_id, timeout: nil)
        request("DELETE /domains/{domainId}/dkim/upgrade", "domains.cancel_dkim_upgrade",
                path: { "domainId" => domain_id }, timeout:)
      end

      # Activates the managed DKIM upgrade once both DKIM CNAME records are verified.
      #
      # Lettermint checks both records again, then starts a grace period in which both keys are published. The upgrade
      # completes at `dkim_transition.completes_after`, when `dkim_mode` changes to `managed_cname`; then you can
      # remove the old DKIM TXT record. HTTP 422 when there is no upgrade or it is not ready.
      #
      # @return [Types::DomainMutationResponse]
      def activate_dkim_upgrade(domain_id, timeout: nil)
        request("POST /domains/{domainId}/dkim/upgrade/activate", "domains.activate_dkim_upgrade",
                path: { "domainId" => domain_id }, timeout:)
      end

      # Starts a DKIM key rotation for a domain with managed DKIM.
      #
      # The DKIM CNAME records stay the same, so no DNS change is needed. Lettermint publishes the new key and keeps
      # both keys published during a grace period. Lettermint also rotates keys on a schedule, so this is only needed
      # to replace a key early. Calling this again during a rotation returns the rotation in progress.
      #
      # @return [Types::DomainMutationResponse]
      def rotate_dkim_key(domain_id, timeout: nil)
        request("POST /domains/{domainId}/dkim/rotate", "domains.rotate_dkim_key",
                path: { "domainId" => domain_id }, timeout:)
      end

      # Reactivates an inactive domain and restarts its DNS verification.
      #
      # A domain becomes inactive (`deactivated_at` is set) when it is not verified for 30 days. Lettermint then
      # removes its DKIM records, and the domain cannot send. For a domain with managed DKIM, reactivation creates two
      # new DKIM CNAME records: update them in your DNS, because the old targets no longer exist. A domain with a DKIM
      # TXT record keeps its record. The domain then starts verification again, with a new 30 days. An active domain
      # is returned unchanged. HTTP 422 (`DOMAIN_REACTIVATION_UNAVAILABLE`) when the domain cannot be reactivated.
      #
      # @return [Types::DomainMutationResponse]
      def reactivate(domain_id, timeout: nil)
        request("POST /domains/{domainId}/reactivate", "domains.reactivate",
                path: { "domainId" => domain_id }, timeout:)
      end
    end
  end
end
