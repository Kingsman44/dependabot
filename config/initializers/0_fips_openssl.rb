# frozen_string_literal: true

require "openssl"

if defined?(OpenSSL::SSL::SSLContext)
  if OpenSSL::SSL.const_defined?(:DEFAULT_DH_CALLBACK)
    OpenSSL::SSL.send(:remove_const, :DEFAULT_DH_CALLBACK)
    OpenSSL::SSL::DEFAULT_DH_CALLBACK = nil
  end

  OpenSSL::SSL::SSLContext::DEFAULT_PARAMS.delete(:tmp_dh_callback)
end
