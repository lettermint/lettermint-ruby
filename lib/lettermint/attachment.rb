# frozen_string_literal: true

require_relative "errors"
require_relative "wire"

module Lettermint
  # A file to send with an email.
  #
  #     Lettermint::Attachment.from_path("invoice.pdf")
  #     Lettermint::Attachment.from_bytes("report.csv", csv, content_type: "text/csv")
  #     Lettermint::Attachment.from_path("logo.png", content_id: "logo") # <img src="cid:logo">
  class Attachment
    # @return [String] the file name the recipient sees
    attr_reader :filename
    # @return [String] the content, Base64-encoded
    attr_reader :content
    # @return [String, nil] the MIME type; the API detects it when it is `nil`
    attr_reader :content_type
    # @return [String, nil] the Content-ID of an inline image, referenced as `cid:<content_id>` in the HTML
    attr_reader :content_id

    class << self
      # @param bytes [String] the raw content; the SDK encodes it
      # @return [Attachment]
      def from_bytes(filename, bytes, content_type: nil, content_id: nil)
        unless bytes.is_a?(String)
          raise ClientValidationError.new("Attachment content must be a string of bytes.", field: "content")
        end

        new(filename, [bytes].pack("m0"), content_type:, content_id:)
      end

      # @param base64 [String] the Base64-encoded content
      # @return [Attachment]
      def from_base64(filename, base64, content_type: nil, content_id: nil)
        new(filename, base64, content_type:, content_id:)
      end

      # Reads a file now, not when the email is sent.
      #
      # @param path [String, Pathname]
      # @param filename [String, nil] the name the recipient sees; the name of the file by default
      # @return [Attachment]
      def from_path(path, filename: nil, content_type: nil, content_id: nil)
        from_bytes(filename || File.basename(path), File.binread(path), content_type:, content_id:)
      end

      # The problem with an attachment in the API's format, or `nil`.
      #
      # @api private
      def problem(filename, content)
        return "An attachment needs a filename." unless filename.is_a?(String) && !filename.empty?
        return "Attachment content must be a Base64 string." unless content.is_a?(String)
        return if content.b.match?(%r{\A[A-Za-z0-9+/\r\n]*={0,2}\s*\z}n)

        "Attachment content is not Base64; use Lettermint::Attachment.from_bytes for raw content."
      end

      private :new
    end

    # @api private
    def initialize(filename, content, content_type:, content_id:)
      problem = self.class.problem(filename, content)
      raise ClientValidationError.new(problem, field: "attachments") if problem

      @filename = filename.dup.freeze
      @content = content.dup.freeze
      @content_type = content_type&.dup&.freeze
      @content_id = content_id&.dup&.freeze
      freeze
    end

    # @return [Hash{String => String}] the attachment in the API's format
    def to_h
      { "filename" => filename, "content" => content, "content_type" => content_type,
        "content_id" => content_id }.compact
    end

    def ==(other)
      other.instance_of?(self.class) && other.to_h == to_h
    end
    alias eql? ==

    def hash
      to_h.hash
    end

    # @return [String] without the content
    def inspect
      "#<#{self.class} filename=#{filename.inspect} content=<#{content.bytesize} Base64 characters>>"
    end
  end
end
