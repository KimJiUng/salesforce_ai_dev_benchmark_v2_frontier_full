# BENCH-SF-012 LWC GraphQL Wire Adapter 설계

## 1. 대안 비교와 선택 기준
* **GraphQL Wire Adapter (`lightning/graphql`)**: Account 데이터와 관련 Contacts를 하나의 네트워크 요청으로 묶어서 가져올 수 있어 성능 이점이 큽니다. 특히 쿼리를 유연하게 작성할 수 있어 오버패칭을 방지합니다.
* **UI API (`getRecord` + `getRelatedListRecords`)**: 각기 다른 어댑터(2번의 Wire)를 사용해야 하므로 코드가 길어지고 네트워크 왕복이 추가됩니다.
* **Apex Controller**: 복잡한 비즈니스 로직이나 보안 권한(with sharing, FLS) 커스터마이징이 필요할 때는 Apex가 가장 강력하지만, 단순 읽기 작업에는 GraphQL을 쓰는 것이 오버헤드가 적습니다.
* **Mobile Offline 필수 여부**: Mobile Offline 환경(Salesforce Mobile App의 Offline Briefcase 등)에서는 LDS(Lightning Data Service) 기반 캐시가 강력하게 작동하는 UI API 어댑터가 가장 안전하지만, **최근 GraphQL 어댑터도 LDS 캐시를 지원**하며 오프라인 모바일 프리페치(Prefetch)에 최적화되고 있어 오프라인 지원을 위한 좋은 선택지가 됩니다.

## 2. 핵심 코드 (JS/HTML) 및 Query 예시

```javascript
// accountGraphPanel.js
import { LightningElement, api, wire } from 'lwc';
import { gql, graphql } from 'lightning/graphql';

// GraphQL Query with variables
const ACCOUNT_QUERY = gql`
    query accountWithContacts($recordId: ID!) {
        uiapi {
            query {
                Account(where: { Id: { eq: $recordId } }) {
                    edges {
                        node {
                            Id
                            Name { value }
                            Industry { value }
                            Contacts(first: 10, orderBy: { Name: { dir: ASC } }) {
                                edges {
                                    node {
                                        Id
                                        Name { value }
                                        Email { value }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
`;

export default class AccountGraphPanel extends LightningElement {
    @api recordId;
    account;
    contacts = [];
    error;

    @wire(graphql, {
        query: ACCOUNT_QUERY,
        variables: '$queryVariables'
    })
    graphqlQueryResult({ data, error }) {
        if (data) {
            const accNode = data.uiapi.query.Account.edges[0]?.node;
            if (accNode) {
                this.account = {
                    Id: accNode.Id,
                    Name: accNode.Name.value,
                    Industry: accNode.Industry?.value
                };
                
                // Parse contacts
                this.contacts = accNode.Contacts.edges.map(edge => {
                    return {
                        Id: edge.node.Id,
                        Name: edge.node.Name.value,
                        Email: edge.node.Email?.value
                    };
                });
            }
            this.error = undefined;
        } else if (error) {
            this.error = error;
            this.account = undefined;
            this.contacts = [];
        }
    }

    get queryVariables() {
        return {
            recordId: this.recordId
        };
    }
}
```

```html
<!-- accountGraphPanel.html -->
<template>
    <lightning-card title="Account (GraphQL)">
        <template lwc:if={error}>
            <p class="slds-text-color_error">Error loading data.</p>
        </template>
        <template lwc:elseif={account}>
            <p>Name: {account.Name}</p>
            <p>Industry: {account.Industry}</p>
            <ul>
                <template for:each={contacts} for:item="contact">
                    <li key={contact.Id}>{contact.Name} - {contact.Email}</li>
                </template>
            </ul>
        </template>
        <template lwc:else>
            <lightning-spinner alternative-text="Loading"></lightning-spinner>
        </template>
    </lightning-card>
</template>
```

## 3. Object / Field Security 주의점
GraphQL Wire Adapter는 내부적으로 **User Interface API(uiapi)**를 사용하므로, 사용자의 CRUD 및 FLS 권한이 자동으로 강제됩니다. 만약 사용자가 Account.Industry에 대한 열람 권한이 없다면 해당 필드는 반환되지 않으므로, UI 코드에서 `?.value` 형태의 Optional Chaining을 통해 안전하게 null 체크를 수행해야 합니다.

## 4. 에러 및 Refresh 처리
* **Refresh**: `refreshGraphQL`를 사용하여 데이터를 수동으로 새로고침할 수 있습니다.
* **Pagination**: 쿼리의 `first: 10` 인자와 `after` 커서를 사용하여 Contacts의 페이지네이션을 구현할 수 있습니다.

## 5. Jest 테스트 전략
GraphQL 어댑터를 테스트할 때는 기존 wire adapter mock 방식과 동일하게 뷰 모델을 설정합니다.
1. `@salesforce/sfdx-lwc-jest`를 활용해 `graphql` 와이어를 가로챕니다.
2. mock JSON을 `graphql.emit(mockJson)`으로 방출하여 정상 렌더링 검증.
3. 데이터가 비었거나 `graphql.error()` 시 에러 메시지 검증.
