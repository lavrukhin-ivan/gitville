-- Actions for BANK event types: what a citizen does with the Bank of Gitville.
-- Signature: see city_util_pkg.
create or replace package bank_actions_pkg as
  procedure open_account    (p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
  procedure salary          (p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
  procedure cash_withdrawal (p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
  procedure transfer        (p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
  procedure open_savings    (p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
  procedure save_money      (p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
  procedure savings_interest(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
  procedure account_fee     (p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
  procedure balance_check   (p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
end bank_actions_pkg;
/
